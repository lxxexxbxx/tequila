import Foundation
import Testing
@testable import TequilaKit

@Suite("게임 실행 (CLI·GUI 공용)")
struct GameLaunchTests {
    @Test func wineGameStartsDetachedAndFinishesLog() throws {
        let home = try WineLauncherTests.makeHome()
        let dir = home.paths.gamesDir.appendingPathComponent("My Game")
        try makeTree(dir, ["My Game.exe": ""])
        try GameStore(paths: home.paths).add(GameProfile(id: "my-game", bottle: "jp", exe: dir.appendingPathComponent("My Game.exe").path, args: ["-x"]))
        let game = try GameStore(paths: home.paths).get("my-game")
        #expect(game.lastPlayedAt == nil)

        let fake = FakeProcessRunner()
        let launch = try GameLaunch.start(game, paths: home.paths, runner: fake, options: .init(detach: true))
        let request = try #require(fake.requests.last { $0.arguments.contains("-x") })
        #expect(request.detached)
        #expect(request.currentDirectory == dir.path)
        #expect(launch.runnerDescription == "jp 보틀")
        #expect(try GameStore(paths: home.paths).get("my-game").lastPlayedAt != nil)

        launch.finish(exitCode: launch.handle.wait())
        let logs = LogWriter.logs(for: game, paths: home.paths)
        #expect(logs.count == 1)
        #expect(logs.first == launch.logFile)
        #expect(LogWriter.tail(of: logs[0]).hasSuffix("종료 코드: 0\n"))
    }

    @Test func nwjsGameNeedsInstalledNWJS() throws {
        let home = try WineLauncherTests.makeHome()
        let dir = home.paths.gamesDir.appendingPathComponent("MV")
        try makeTree(dir, ["Game.exe": "", "nw.dll": "", "package.json": #"{"name":"mv","main":"www/index.html"}"#])
        let game = GameProfile(id: "mv", bottle: "jp", exe: dir.appendingPathComponent("Game.exe").path, launcher: .nwjs)
        #expect(throws: TequilaError.self) { try GameLaunch.start(game, paths: home.paths, runner: FakeProcessRunner()) }

        try makeTree(home.paths.nwjsDir("0.121.0"), ["nwjs.app/Contents/MacOS/nwjs": ""])
        let fake = FakeProcessRunner()
        let launch = try GameLaunch.start(game, paths: home.paths, runner: fake)
        #expect(fake.requests.last?.executable.hasSuffix("nwjs.app/Contents/MacOS/nwjs") == true)
        #expect(launch.runnerDescription == "맥용 NW.js 0.121.0")
        launch.forceStop()
        #expect((launch.handle as? FakeProcessRunner.FakeHandle)?.signals == [SIGKILL])
        #expect(LogWriter.logs(for: game, paths: home.paths).count == 1)
    }

    @Test func logsMatchOnlyTheirGame() throws {
        let home = try TempHome()
        let dir = home.paths.logsDir("jp")
        try makeTree(dir, [
            "20261206-190000-Game.log": "", "20261206-200000-Game.log": "", "20261206-210000-Other.log": "", "notes.txt": "",
        ])
        let game = GameProfile(id: "g", bottle: "jp", exe: "C:\\Games\\Game.exe")
        #expect(LogWriter.logs(for: game, paths: home.paths).map(\.lastPathComponent) == ["20261206-200000-Game.log", "20261206-190000-Game.log"])
    }
}
