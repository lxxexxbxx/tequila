import ArgumentParser
import Foundation
import TequilaKit

extension GameLauncher: ExpressibleByArgument {}

struct NWJSCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "nwjs",
        abstract: "맥용 NW.js 관리. RPG Maker MV/MZ 등 NW.js 게임을 Wine 없이 실행할 때 쓴다",
        discussion: """
        윈도우판 RPG Maker MV/MZ 게임에 든 32비트 NW.js는 Wine에서 시작하자마자 죽는다.
        게임 본체(www/, js/)는 HTML5라서 맥용 NW.js로 게임 폴더를 열면 그대로 돌아간다.
        nw.dll과 package.json이 있는 게임은 import·game add 때 자동으로 NW.js 실행으로 등록된다.
        """,
        subcommands: [Install.self, List.self]
    )

    struct Install: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "nwjs.io에서 맥용 NW.js를 받아 설치 (체크섬 확인)")

        @Argument(help: "버전 (예: 0.121.0). 생략하면 현재 안정 버전")
        var version: String?

        func run() throws {
            let ctx = AppContext.make()
            let v = try NWJSManager(paths: ctx.paths, runner: ctx.runner).install(version: version) { Console.print($0) }
            Console.print("NW.js \(v) 준비 완료")
        }
    }

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "설치된 맥용 NW.js 버전")

        func run() throws {
            let ctx = AppContext.make()
            let versions = NWJSManager(paths: ctx.paths, runner: ctx.runner).installedVersions()
            if versions.isEmpty {
                Console.print("설치된 NW.js가 없습니다: tequila nwjs install")
            }
            for (i, v) in versions.enumerated() { Console.print(i == 0 ? "\(v) (사용)" : v) }
        }
    }
}

/// 맥용 NW.js로 게임 실행
enum NWJSFlow {
    static func execute(ctx: AppContext, game: GameProfile, extraEnv: [String: String], detach: Bool, verbose: Bool) throws -> Int32 {
        let home = ctx.paths.userHome.path
        let manager = NWJSManager(paths: ctx.paths, runner: ctx.runner)
        guard let nwjs = manager.executable() else {
            throw TequilaError.user("맥용 NW.js가 없습니다. 먼저 설치하세요: tequila nwjs install")
        }
        let exe = HomePath.expand(game.exe, home: home)
        guard let appDir = NWJSApp.appDirectory(forExe: exe) else {
            throw TequilaError.user("NW.js 게임 폴더가 아닙니다 (exe 옆에 nw.dll, package.json 필요): \(game.exe) — Wine으로 실행하려면 tequila game launcher \(game.id) wine")
        }
        let work = ctx.paths.nwjsGameDir(game.id)
        let runDir = try NWJSApp.runDirectory(appDir: appDir, id: game.id, workDir: work)
        let arguments = ["--user-data-dir=\(work.appendingPathComponent("profile").path)"] + game.args + [runDir.path]
        let version = manager.installedVersions().first ?? "?"

        let logsDir = ctx.paths.logsDir(game.bottle)
        let log = try LogWriter.createNative(
            in: logsDir, exeName: game.id, command: [nwjs.path] + arguments,
            runner: "맥용 NW.js \(version)", workingDirectory: appDir.path, start: Date()
        )
        _ = LogWriter.prune(logsDir)
        var env = ProcessInfo.processInfo.environment
        for (k, v) in game.env.merging(extraEnv, uniquingKeysWith: { $1 }) { env[k] = v }
        let handle = try ctx.runner.start(ProcessRequest(
            executable: nwjs.path, arguments: arguments, environment: env,
            currentDirectory: appDir.path, output: verbose ? .tee(log) : .file(log), detached: detach
        ))
        if detach {
            Console.print("PID \(handle.pid)")
            Console.print("로그: \(log.path)")
            return 0
        }
        Console.print("로그: \(log.path)")
        let code = LaunchFlow.waitForwardingInterrupt(handle) { handle.sendSignal(SIGKILL) }
        LogWriter.appendFooter(to: log, end: Date(), exitCode: code)
        return code
    }
}
