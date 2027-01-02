import ArgumentParser
import TequilaKit
import Foundation

struct GameCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "game",
        abstract: L("게임 프로필 관리 (games.json)"),
        subcommands: [Add.self, List.self, Remove.self, Launcher.self, RecipeSwitch.self]
    )

    struct Add: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: L("게임 프로필 등록"),
            discussion: L("예: tequila game add sample-rpg --bottle jp --exe ~/Games/rpg/Game.exe --title \"예시 RPG\" -- -windowed")
        )

        @Argument(help: ArgumentHelp(L("게임 id (소문자, 숫자, _, -)")))
        var id: String

        @Option(help: ArgumentHelp(L("실행할 보틀")))
        var bottle: String

        @Option(help: ArgumentHelp(L("실행 파일 (macOS 경로 또는 C:\\ 경로)")))
        var exe: String

        @Option(help: ArgumentHelp(L("표시 이름")))
        var title: String?

        @Option(name: .customLong("env"), help: ArgumentHelp(L("게임 전용 환경변수 KEY=VALUE (여러 번 가능)")))
        var env: [String] = []

        @Option(name: .customLong("dll"), help: ArgumentHelp(L("게임 전용 DLL 오버라이드 이름=모드 (여러 번 가능)")))
        var dll: [String] = []

        @Option(help: ArgumentHelp(L("실행 방식: wine 또는 nwjs (맥용 NW.js). 생략하면 exe 옆에 nw.dll·package.json이 있을 때 nwjs")))
        var launcher: GameLauncher?

        @Argument(parsing: .postTerminator, help: ArgumentHelp(L("게임에 넘길 인자 (-- 뒤)")))
        var args: [String] = []

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            try Identifier.validate(id, kind: L("게임"))
            _ = try BottleStore(paths: ctx.paths).load(bottle)
            let target = try ExecutableTarget.classify(exe, currentDirectory: FileManager.default.currentDirectoryPath)
            var overrides: [String: String] = [:]
            for item in dll {
                let (name, mode) = try DllOverrides.parseAssignment(item)
                overrides[name] = mode
            }
            let chosen = launcher ?? (NWJSApp.appDirectory(forExe: target.path) != nil ? .nwjs : .wine)
            let profile = GameProfile(
                id: id, title: title, bottle: bottle, exe: target.path, args: args,
                env: try EnvironmentKey.parseAssignments(env), dllOverrides: overrides, launcher: chosen
            )
            try GameStore(paths: ctx.paths).add(profile)
            let home = ctx.paths.userHome.path
            Console.print(L("등록했습니다: \(id) → \(bottle) : \(HomePath.abbreviate(target.path, home: home))"))
            if chosen == .nwjs { LauncherCommand.explainNWJS(ctx) }
            if target.path.hasPrefix("/"), !target.path.hasPrefix(ctx.paths.gamesDir.path + "/") {
                Console.warning(L("게임 폴더(\(HomePath.abbreviate(ctx.paths.gamesDir.path, home: home))) 밖의 경로입니다. 다른 기기에서도 쓰려면 게임 폴더 아래로 옮기는 것을 권장합니다."))
            }
        }
    }

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("등록된 게임과 마지막 실행 시각"))

        func run() throws {
            let ctx = AppContext.make()
            let games = try GameStore(paths: ctx.paths).all()
            guard !games.isEmpty else {
                Console.print(L("등록된 게임이 없습니다. `tequila game add`로 등록하세요."))
                return
            }
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm"
            let bottles = Set(BottleStore(paths: ctx.paths).all().map(\.name))
            let rows = games.map { g in
                [
                    g.id,
                    g.title ?? "-",
                    bottles.contains(g.bottle) ? g.bottle : L("\(g.bottle) (없음)"),
                    g.lastPlayedAt.map { f.string(from: $0) } ?? "-",
                    g.exe,
                ]
            }
            Console.table(["ID", L("제목"), L("보틀"), L("마지막 실행"), L("실행 파일")], rows)
        }
    }

    struct Launcher: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: L("게임 실행 방식 바꾸기: wine(보틀의 Wine) 또는 nwjs(맥용 NW.js)")
        )

        @Argument(help: ArgumentHelp(L("게임 id")))
        var id: String

        @Argument(help: ArgumentHelp(L("wine 또는 nwjs")))
        var launcher: GameLauncher

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            let store = GameStore(paths: ctx.paths)
            var game = try store.get(id)
            if launcher == .nwjs, NWJSApp.appDirectory(forExe: HomePath.expand(game.exe, home: ctx.paths.userHome.path)) == nil {
                throw TequilaError.user(L("NW.js 게임 폴더가 아닙니다 (exe 옆에 nw.dll, package.json 필요): \(game.exe)"))
            }
            game.launcher = launcher
            try store.update(game)
            Console.print("\(id): \(launcher == .nwjs ? L("맥용 NW.js로 실행") : L("Wine으로 실행"))")
            if launcher == .nwjs { LauncherCommand.explainNWJS(ctx) }
        }
    }

    struct Remove: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("프로필만 삭제. 게임 파일은 건드리지 않음"))

        @Argument(help: ArgumentHelp(L("게임 id")))
        var id: String

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            let store = GameStore(paths: ctx.paths)
            _ = try store.get(id)
            try store.remove([id])
            Console.print(L("프로필을 지웠습니다: \(id) (게임 파일은 그대로)"))
        }
    }
}

struct PlayCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "play",
        abstract: L("게임 프로필대로 실행하고 마지막 실행 시각 갱신. Wine 종료 코드를 그대로 돌려줌")
    )

    @Argument(help: ArgumentHelp(L("게임 id")))
    var id: String

    @Flag(help: "WINEDEBUG=err+all,warn+module")
    var debug = false

    @Option(name: .customLong("env"), help: ArgumentHelp(L("이번 실행에만 쓸 환경변수 KEY=VALUE")))
    var env: [String] = []

    @Flag(help: ArgumentHelp(L("시작만 하고 PID와 로그 경로를 출력한 뒤 종료")))
    var detach = false

    @Flag(name: .shortAndLong, help: ArgumentHelp(L("Wine 출력을 터미널에도 표시")))
    var verbose = false

    @Flag(name: .customLong("no-steam-wait"), help: ArgumentHelp(L("Steam 게임이어도 Steam 클라이언트 로그인을 기다리지 않음")))
    var noSteamWait = false

    @Flag(name: .customLong("no-recipe"), help: ArgumentHelp(L("이번 한 번만 레시피의 값과 준비 확인 없이 켬 (켜는 방법은 그대로)")))
    var noRecipe = false

    func run() throws {
        let ctx = AppContext.make()
        let store = GameStore(paths: ctx.paths)
        let game = try store.get(id)
        if !noRecipe, let (_, check) = try RecipeNeeds(paths: ctx.paths).check(game) {
            if let minimum = check.unsupportedMacOS {
                throw TequilaError.user(L("이 레시피에는 macOS \(minimum) 이상이 필요합니다. 레시피 없이 켜려면 --no-recipe"))
            }
            guard check.missing.isEmpty else {
                throw TequilaError.user(L("빠진 것이 있어 켜지 않았습니다: \(check.missing.map(\.title).joined(separator: ", "))\n준비하려면: tequila recipe prepare \(id)"))
            }
            if let dxvk = check.differentDXVK {
                Console.print(Console.paint(L("확인한 버전은 DXVK \(dxvk.verified), 지금은 \(dxvk.current)입니다 (바꾸려면 tequila recipe prepare \(id))"), .dim))
            }
        }
        let target = try LaunchTarget.resolve(
            game, among: (try? store.all()) ?? [], extraEnv: try EnvironmentKey.parseAssignments(env), paths: ctx.paths, runner: ctx.runner
        )
        if !noSteamWait, target.waitsForSteam {
            try SteamClient(bottle: game.bottle, paths: ctx.paths, runner: ctx.runner).prepare(
                among: (try? store.all()) ?? [],
                start: { steam in
                    let launch = try GameLaunch.start(steam, paths: ctx.paths, runner: ctx.runner, options: .init(detach: true))
                    Console.print(L("Steam을 켭니다 (\(steam.bottle) 보틀, PID \(launch.handle.pid))"))
                },
                onChange: { status in
                    if status != .ready { Console.print(Console.paint(status.description, .dim)) }
                }
            )
        }
        let launch = try GameLaunch.start(target.profile, paths: ctx.paths, runner: ctx.runner, options: .init(
            extraEnv: target.extraEnv, debug: debug, detach: detach, verbose: verbose, useRecipe: !noRecipe
        ))
        if target.profile.id != game.id { try? store.markPlayed(game.id) }
        Console.print("\(game.displayTitle) (\(launch.runnerDescription))")
        for w in launch.warnings { Console.warning(w) }
        for n in launch.notes { Console.print(n) }
        if let notice = target.notice { Console.print(notice) }
        if detach {
            Console.print("PID \(launch.handle.pid)")
            if let log = launch.logFile { Console.print(L("로그: \(log.path)")) }
            return
        }
        if let log = launch.logFile { Console.print(L("로그: \(log.path)")) }
        let code = LaunchFlow.waitForwardingInterrupt(launch.handle) {
            Console.errorRaw(L("5초 안에 끝나지 않아 강제 종료"))
            launch.forceStop()
        }
        for note in launch.finish(exitCode: code) { Console.print(Console.paint(note, .dim)) }
        if code != 0 { throw ExitCode(code) }
    }
}

enum LauncherCommand {
    /// NW.js가 아직 없으면 설치 방법을 알림
    static func explainNWJS(_ ctx: AppContext) {
        Console.print(Console.paint(L("  맥용 NW.js로 실행합니다 (Wine 없이). 세이브는 게임 폴더 안 그대로"), .dim))
        if NWJSManager(paths: ctx.paths, runner: ctx.runner).installedVersions().isEmpty {
            Console.warning(L("맥용 NW.js가 아직 없습니다: tequila nwjs install"))
        }
    }
}
