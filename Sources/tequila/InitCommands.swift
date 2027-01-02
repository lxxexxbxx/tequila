import ArgumentParser
import TequilaKit
import Foundation

extension AppContext {
    /// autoExport가 켜진 기기면 설정 파일을 갱신함. 실패해도 명령 자체는 성공으로 둠
    func syncSetup() {
        do {
            try SetupManager(paths: paths, runner: runner).autoExportIfEnabled()
        } catch {
            Console.warning(L("tequila-setup.json 갱신 실패: \(error.localizedDescription)"))
        }
    }
}

struct InitCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "init",
        abstract: L("이 기기 세팅: 게임 폴더 준비, 런타임 설치, tequila-setup.json대로 보틀·게임 재현"),
        discussion: L("""
        다른 맥에서 옮겨 온 ~/games/tequila-setup.json이 있으면 그대로 적용함 (런타임 설치, 보틀 생성,
        렌더러·폰트 적용, 게임 등록). 없으면 런타임만 설치함. 여러 번 실행해도 안전함
        끝나면 이 기기의 상태를 tequila-setup.json에 쓰고, 이후 설정이 바뀔 때마다 자동으로 갱신함
        """)
    )

    @Option(help: ArgumentHelp(L("적용할 설정 파일. 생략하면 게임 폴더의 tequila-setup.json")))
    var config: String?

    func run() throws {
        let ctx = AppContext.make()
        Console.print(Console.paint("tequila init", .bold))
        Console.print(L("데이터: \(ctx.paths.home.path)"))
        Console.print(L("게임 폴더: \(ctx.paths.gamesDir.path)"))

        // Rosetta 2가 없으면 Wine을 실행할 수 없음 (설치는 사용자가 직접)
        let rosetta = Doctor(paths: ctx.paths, runner: ctx.runner).checkRosetta()
        if rosetta.status == .fail {
            throw TequilaError.environment(L("Rosetta 2가 없습니다. 먼저 설치하세요: softwareupdate --install-rosetta --agree-to-license"))
        }

        let manager = SetupManager(paths: ctx.paths, runner: ctx.runner)
        var setup: SetupFile?
        if let config {
            let expanded = (config as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded.hasPrefix("/") ? expanded : (FileManager.default.currentDirectoryPath as NSString).appendingPathComponent(expanded))
            guard FileOps.exists(url) else { throw TequilaError.user(L("설정 파일이 없습니다: \(url.path)")) }
            setup = try manager.load(url)
            Console.print(L("설정 파일: \(url.path)"))
        } else if FileOps.exists(ctx.paths.setupFile) {
            setup = try manager.load(ctx.paths.setupFile)
            Console.print(L("설정 파일: \(ctx.paths.setupFile.path)"))
        } else {
            Console.print(L("설정 파일 없음, 런타임만 준비합니다"))
        }
        Console.print()

        let installPrinter = ProgressReporter()
        let rendererPrinter = RendererEventPrinter()
        let report = try manager.apply(setup, observer: SetupObserver(
            log: { Console.print("• \($0)") },
            warning: { Console.warning($0) },
            runtime: { installPrinter.handle($0) },
            renderer: { rendererPrinter.handle($0) }
        ))

        try manager.setAutoExport(true)
        let written = try manager.export()

        Console.print()
        Console.print(Console.paint(L("세팅 완료"), .green))
        func line(_ label: String, _ items: [String]) {
            if !items.isEmpty { Console.print("  \(label): \(items.joined(separator: ", "))") }
        }
        line(L("설치한 런타임"), report.installedRuntimes)
        line(L("만든 보틀"), report.createdBottles)
        line(L("설정을 맞춘 보틀"), report.updatedBottles)
        line(L("등록한 게임"), report.addedGames)
        line(L("갱신한 게임"), report.updatedGames)
        line(L("레지스트리 세이브를 가져온 보틀"), report.restoredRegistry)
        if !report.missingGameFiles.isEmpty {
            Console.print(L("  게임 파일 없음(복사 필요): \(report.missingGameFiles.joined(separator: ", "))"))
        }
        Console.print(L("  설정 파일: \(written.path) (설정이 바뀌면 자동 갱신)"))
        Console.print()
        DoctorCommand.printChecks(Doctor(paths: ctx.paths, runner: ctx.runner).run())
    }
}

struct ExportCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "export",
        abstract: L("이 기기의 런타임·보틀·게임 설정을 tequila-setup.json으로 저장 (다른 기기에서 tequila init으로 재현)")
    )

    @Option(help: ArgumentHelp(L("저장할 위치. 생략하면 게임 폴더의 tequila-setup.json")))
    var to: String?

    func run() throws {
        let ctx = AppContext.make()
        let manager = SetupManager(paths: ctx.paths, runner: ctx.runner)
        var url: URL?
        if let to {
            let expanded = (to as NSString).expandingTildeInPath
            url = URL(fileURLWithPath: expanded.hasPrefix("/") ? expanded : (FileManager.default.currentDirectoryPath as NSString).appendingPathComponent(expanded))
        } else {
            try manager.setAutoExport(true)
        }
        let written = try manager.export(to: url)
        let setup = try manager.load(written)
        Console.print(L("저장했습니다: \(written.path)"))
        Console.print(L("  런타임 \(setup.runtimes.map(\.id).joined(separator: ", ")), 보틀 \(setup.bottles.count)개, 게임 \(setup.games.count)개"))
    }
}
