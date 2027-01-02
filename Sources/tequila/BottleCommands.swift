import ArgumentParser
import TequilaKit
import Foundation

extension Renderer: ExpressibleByArgument {}

struct CreateCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "create",
        abstract: L("보틀 생성 후 prefix 초기화")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름 (소문자, 숫자, _, -)")))
    var name: String

    @Option(help: ArgumentHelp(L("런타임 id. 생략하면 기본 런타임")))
    var runtime: String?

    @Option(help: ArgumentHelp(L("LANG, LC_ALL 값 (예: ja_JP.UTF-8)")))
    var locale: String?

    @Flag(help: ArgumentHelp(L("--locale ja_JP.UTF-8 의 줄임")))
    var jp = false

    @Option(help: ArgumentHelp(L("렌더러 (wined3d, dxvk, d3dmetal). 생략하면 gptk 런타임은 d3dmetal, 그 외는 wined3d")))
    var renderer: Renderer?

    func validate() throws {
        if jp && locale != nil {
            throw ValidationError(L("--jp와 --locale은 함께 쓸 수 없습니다"))
        }
    }

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        let effectiveLocale = jp ? "ja_JP.UTF-8" : locale
        let printer = RendererEventPrinter()
        let config = try BottleOperations(paths: ctx.paths, runner: ctx.runner).create(
            name: name, runtime: runtime, locale: effectiveLocale, renderer: renderer,
            log: { Console.print($0) }, rendererEvents: { printer.handle($0) }
        )
        if config.renderer == .dxvk { RendererCommand.printSummary(config) }
    }
}

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: L("보틀 목록: 이름, 런타임, 렌더러, 로케일, 디스크 사용량")
    )

    func run() throws {
        let ctx = AppContext.make()
        let manager = BottleManager(paths: ctx.paths, runner: ctx.runner)
        let bottles = manager.store.all()
        guard !bottles.isEmpty else {
            Console.print(L("보틀이 없습니다. `tequila create <이름>`으로 만드세요."))
            return
        }
        let defaultID = manager.runtimes.defaultRuntimeID()
        let rows = bottles.map { b in
            [
                b.name,
                b.runtime ?? L("\(defaultID ?? "-") (기본)"),
                b.renderer.rawValue,
                b.locale ?? "-",
                FileOps.formatBytes(manager.diskUsage(b.name)),
            ]
        }
        Console.table([L("이름"), L("런타임"), L("렌더러"), L("로케일"), L("디스크")], rows)
    }
}

struct InfoCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "info",
        abstract: L("보틀 설정 전체와 최종 합성 환경변수 출력")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    func run() throws {
        let ctx = AppContext.make()
        let manager = BottleManager(paths: ctx.paths, runner: ctx.runner)
        let config = try manager.store.load(name)
        let json = try JSONFile.makeEncoder().encode(config)

        Console.print(Console.paint("[\(config.name)]", .bold))
        Console.print(L("경로: \(ctx.paths.bottleDir(name).path)"))
        Console.print("prefix: \(ctx.paths.prefixDir(name).path)\(FileOps.isDirectory(ctx.paths.prefixDir(name)) ? "" : L("  (없음)"))")
        Console.print()
        Console.print(Console.paint("bottle.json", .bold))
        Console.print(String(decoding: json, as: UTF8.self))
        Console.print()

        let inherited = ProcessInfo.processInfo.environment
        do {
            let resolved = try manager.resolve(config, inherited: inherited)
            Console.print(Console.paint(L("런타임"), .bold) + ": \(resolved.runtime.id) (\(resolved.runtime.wineVersionString))")
            Console.print("wine: \(resolved.wine.path)")
            Console.print()
            Console.print(Console.paint(L("합성 환경변수 (현재 환경과 다른 것)"), .bold))
            let changed = resolved.environment.variables
                .filter { inherited[$0.key] != $0.value }
                .sorted { $0.key < $1.key }
            for (k, v) in changed { Console.print("  \(k)=\(v)") }
            if !resolved.environment.removedInherited.isEmpty {
                Console.print(L("  (상속 환경에서 제거: \(resolved.environment.removedInherited.joined(separator: ", ")))"))
            }
            for w in resolved.environment.warnings { Console.warning(w) }
        } catch let error as TequilaError {
            Console.warning(L("환경을 합성할 수 없습니다: \(error.message)"))
        }
    }
}

struct SetCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "set",
        abstract: L("보틀 설정 변경"),
        discussion: L("""
        tequila set <이름> runtime <id|default>   # default면 기본 런타임을 따름
        tequila set <이름> locale <값|none>   # none이면 상속값 유지
        tequila set <이름> crash-dialog <on|off>   # off면 프로그램이 죽어도 Wine 크래시 대화상자를 띄우지 않음
        """)
    )

    enum Key: String, ExpressibleByArgument, CaseIterable {
        case runtime, locale
        case crashDialog = "crash-dialog"
    }

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("바꿀 항목 (runtime, locale, crash-dialog)")))
    var key: Key

    @Argument(help: ArgumentHelp(L("값")))
    var value: String

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        let store = BottleStore(paths: ctx.paths)
        var config = try store.load(name)
        if key == .crashDialog {
            guard let shown = ["on": true, "off": false][value.lowercased()] else {
                throw ValidationError(L("crash-dialog 값은 on 또는 off입니다"))
            }
            try CrashDialogSetting(paths: ctx.paths, runner: ctx.runner).set(bottle: name, shown: shown)
            Console.print("\(name).crash-dialog = \(shown ? "on" : "off")")
            return
        }
        switch key {
        case .runtime:
            let target: String? = (value == "default" || value == "none") ? nil : value
            if let target { _ = try RuntimeStore(paths: ctx.paths).runtime(target) }
            try RuntimeStore(paths: ctx.paths).checkRuntimeChange(config, to: target)
            config.runtime = target
            Console.print("\(name).runtime = \(config.runtime ?? L("null (기본 런타임)"))")
        case .locale:
            config.locale = (value == "none" || value.isEmpty) ? nil : value
            Console.print("\(name).locale = \(config.locale ?? L("null (상속값 유지)"))")
        case .crashDialog: break
        }
        try store.save(config)
    }
}

struct EnvCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "env",
        abstract: L("보틀 환경변수 관리"),
        discussion: L("""
        tequila env <이름> set KEY=VALUE
        tequila env <이름> unset KEY
        tequila env <이름> list
        """)
    )

    enum Action: String, ExpressibleByArgument, CaseIterable {
        case set, unset, list
    }

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("동작 (set, unset, list)")))
    var action: Action

    @Argument(help: ArgumentHelp(L("KEY=VALUE 또는 KEY")))
    var item: String?

    func validate() throws {
        if action != .list && item == nil {
            throw ValidationError(L("\(action.rawValue)에는 \(action == .set ? "KEY=VALUE" : "KEY")가 필요합니다"))
        }
    }

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        let store = BottleStore(paths: ctx.paths)
        var config = try store.load(name)
        switch action {
        case .list:
            if config.env.isEmpty { Console.print(L("(없음)")) }
            for (k, v) in config.env.sorted(by: { $0.key < $1.key }) { Console.print("\(k)=\(v)") }
            return
        case .set:
            let (k, v) = try EnvironmentKey.parseAssignment(item!)
            if k == "WINEDLLOVERRIDES" {
                Console.warning(L("WINEDLLOVERRIDES는 dllOverrides·렌더러 설정과 합쳐집니다 (같은 DLL은 이 값이 이김). `tequila dll`을 권장합니다"))
            }
            if k == "WINEPREFIX" {
                Console.warning(L("WINEPREFIX를 바꾸면 이 보틀의 prefix 대신 다른 경로를 쓰게 됩니다"))
            }
            config.env[k] = v
            Console.print("\(k)=\(v)")
        case .unset:
            let key = item!
            guard config.env.removeValue(forKey: key) != nil else {
                throw TequilaError.user(L("설정돼 있지 않은 변수입니다: \(key)"))
            }
            Console.print(L("지웠습니다: \(key)"))
        }
        try store.save(config)
    }
}

struct DllCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dll",
        abstract: L("보틀 DLL 오버라이드 관리 (bottle.json의 dllOverrides)"),
        discussion: L("""
        tequila dll <이름> set d3d9=n,b   # 모드: n, b, n,b, b,n, 빈 값(비활성)
        tequila dll <이름> unset d3d9
        tequila dll <이름> list
        """)
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("동작 (set, unset, list)")))
    var action: EnvCommand.Action

    @Argument(help: ArgumentHelp(L("이름=모드 또는 이름")))
    var item: String?

    func validate() throws {
        if action != .list && item == nil {
            throw ValidationError(L("\(action.rawValue)에는 DLL 이름이 필요합니다"))
        }
    }

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        let store = BottleStore(paths: ctx.paths)
        var config = try store.load(name)
        switch action {
        case .list:
            let renderer = RendererOverrides.overrides(for: config)
            if config.dllOverrides.isEmpty && renderer.isEmpty { Console.print(L("(없음)")) }
            for (k, v) in config.dllOverrides.sorted(by: { $0.key < $1.key }) { Console.print("\(k)=\(v)") }
            for (k, v) in renderer.sorted(by: { $0.key < $1.key }) where config.dllOverrides[k] == nil {
                Console.print(Console.paint(L("\(k)=\(v)  (렌더러 \(config.renderer.rawValue))"), .dim))
            }
            return
        case .set:
            let (dll, mode) = try DllOverrides.parseAssignment(item!)
            config.dllOverrides[dll] = mode
            Console.print("\(dll)=\(mode)")
        case .unset:
            let dll = DllOverrides.normalize(item!)
            guard config.dllOverrides.removeValue(forKey: dll) != nil else {
                throw TequilaError.user(L("설정돼 있지 않은 DLL입니다: \(dll)"))
            }
            Console.print(L("지웠습니다: \(dll)"))
        }
        try store.save(config)
    }
}

struct ResetCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "reset",
        abstract: L("prefix/만 휴지통으로 보내고 다시 초기화. 설정은 유지")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Flag(name: .shortAndLong, help: ArgumentHelp(L("확인 없이 진행")))
    var yes = false

    func run() throws {
        let ctx = AppContext.make()
        _ = try BottleStore(paths: ctx.paths).load(name)
        guard try Console.confirm(L("보틀 \(name)의 prefix(설치한 게임 데이터 포함)를 휴지통으로 보내고 다시 만들까요?"), assumeYes: yes) else {
            Console.print(L("취소했습니다."))
            return
        }
        let printer = RendererEventPrinter()
        try BottleOperations(paths: ctx.paths, runner: ctx.runner).reset(
            name: name, log: { Console.print($0) }, rendererEvents: { printer.handle($0) }
        )
    }
}

struct DeleteCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "delete",
        abstract: L("보틀 디렉터리 전체를 휴지통으로. 이 보틀을 쓰는 게임 프로필도 함께 지울지 물음")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Flag(name: .shortAndLong, help: ArgumentHelp(L("확인 없이 진행 (게임 프로필도 함께 삭제)")))
    var yes = false

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        let manager = BottleManager(paths: ctx.paths, runner: ctx.runner)
        _ = try manager.store.load(name)
        let games = GameStore(paths: ctx.paths)
        let users = try games.using(bottle: name)

        guard try Console.confirm(L("보틀 \(name)을(를) 휴지통으로 옮길까요?"), assumeYes: yes) else {
            Console.print(L("취소했습니다."))
            return
        }
        var removeGames = false
        if !users.isEmpty {
            Console.print(L("이 보틀을 쓰는 게임 프로필:"))
            for g in users { Console.print("  - \(g.id) (\(g.displayTitle))") }
            removeGames = try Console.confirm(L("게임 프로필도 함께 지울까요? (게임 파일은 건드리지 않습니다)"), assumeYes: yes)
        }
        try manager.delete(name)
        Console.print(L("휴지통으로 옮겼습니다: \(name)"))
        let saves = ctx.paths.savesDir(name)
        if FileOps.exists(saves) {
            Console.print(L("세이브 폴더는 남겨 두었습니다: \(HomePath.abbreviate(saves.path, home: ctx.paths.userHome.path)) (같은 이름으로 다시 만들면 연결됩니다)"))
        }
        if removeGames {
            try games.remove(users.map(\.id))
            Console.print(L("게임 프로필 \(users.count)개를 지웠습니다"))
        } else if !users.isEmpty {
            Console.warning(L("남은 게임 프로필은 보틀이 없어 실행되지 않습니다: \(users.map(\.id).joined(separator: ", "))"))
        }
    }
}

struct OpenCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "open",
        abstract: L("prefix/drive_c를 Finder로 열기")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    func run() throws {
        let ctx = AppContext.make()
        _ = try BottleStore(paths: ctx.paths).load(name)
        let driveC = ctx.paths.prefixDir(name).appendingPathComponent("drive_c")
        guard FileOps.isDirectory(driveC) else {
            throw TequilaError.environment(L("drive_c가 없습니다: \(driveC.path), `tequila reset \(name)`"))
        }
        let result = try ctx.runner.run(ProcessRequest(executable: "/usr/bin/open", arguments: [driveC.path]))
        guard result.succeeded else {
            throw TequilaError.environment(L("Finder로 열지 못했습니다: \(result.stderr)"))
        }
        Console.print(driveC.path)
    }
}
