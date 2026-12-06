import Foundation
import Testing
@testable import TequilaKit

@Suite("steamcmd 받기 흐름")
struct SteamDownloadTests {
    static let storeJSON = #"{"77":{"success":true,"data":{"name":"Some Game","platforms":{"windows":true}}}}"#

    func steam(_ home: TempHome, runner: any ProcessRunner = FakeProcessRunner()) -> SteamCMD {
        SteamCMD(paths: home.paths, runner: runner, fetch: { _ in Data(Self.storeJSON.utf8) })
    }

    /// 가짜 steamcmd.sh: body를 실행하는 셸 스크립트
    func installFakeSteamCMD(_ home: TempHome, body: String) throws {
        try FileManager.default.createDirectory(at: home.paths.steamcmdDir, withIntermediateDirectories: true)
        let script = home.paths.steamcmdDir.appendingPathComponent("steamcmd.sh")
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    }

    @Test func parsesProgressLines() {
        let p = SteamCMD.parseProgress(" Update state (0x61) downloading, progress: 12.50 (125 / 1000)")
        #expect(p == SteamProgress(state: "downloading", fraction: 0.125, received: 125, total: 1000))
        #expect(p?.stateText == "받는 중")
        #expect(SteamCMD.parseProgress("Update state (0x5) verifying install, progress: 100.00 (5 / 5)")?.stateText == "파일 검사 중")
        #expect(SteamCMD.parseProgress("Success! App '1' fully installed.") == nil)
        #expect(SteamCMD.parseProgress("Update state (0x0) unknown, progress: 0.00 (0 / 0)") == nil)
    }

    @Test func detectsLoginProblems() {
        #expect(SteamCMD.loginProblem("password:") != nil)
        #expect(SteamCMD.loginProblem("Cached credentials not found.") != nil)
        #expect(SteamCMD.loginProblem("This account is protected by a Steam Guard mobile authenticator.") != nil)
        #expect(SteamCMD.loginProblem("FAILED (Invalid Password)") != nil)
        #expect(SteamCMD.loginProblem("Logging in using cached credentials.") == nil)
        #expect(SteamCMD.loginProblem("Logging in user 'me' to Steam Public...OK") == nil)
        #expect(SteamCMD.lastError(in: ["a", "ERROR! Failed to install app '1' (No subscription)", "b"])?.contains("No subscription") == true)
    }

    @Test func planUsesTitleFolderThenExistingFolder() throws {
        let home = try TempHome()
        let steam = steam(home)
        let fresh = try steam.plan(appid: 77)
        #expect(fresh.target.lastPathComponent == "Some Game")
        #expect(fresh.displayName == "Some Game")
        #expect(!fresh.isUpdate)

        let old = steam.libraryDir.appendingPathComponent("old-name/steamapps", isDirectory: true)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data(SteamTests.acf(appid: 77, name: "Some Game", flags: 4).utf8).write(to: old.appendingPathComponent("appmanifest_77.acf"))
        let update = try steam.plan(appid: 77)
        #expect(update.target.lastPathComponent == "old-name")
        #expect(update.isUpdate)

        // steamcmd가 소문자로 바꾼 폴더는 제목 대소문자로 받는다
        try FileManager.default.moveItem(at: old.deletingLastPathComponent(), to: steam.libraryDir.appendingPathComponent("some game"))
        let lower = try steam.plan(appid: 77)
        #expect(lower.target.lastPathComponent == "Some Game")
        #expect(lower.isUpdate)
        #expect(throws: TequilaError.self) { try steam.plan(appid: 0) }
    }

    @Test func planRejectsFolderOfAnotherGame() throws {
        let home = try TempHome()
        let steam = steam(home)
        let dir = home.url.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("steamapps"), withIntermediateDirectories: true)
        try Data(SteamTests.acf(appid: 5, name: "Other", flags: 4).utf8).write(to: dir.appendingPathComponent("steamapps/appmanifest_5.acf"))
        #expect(throws: TequilaError.self) { try steam.plan(appid: 77, dir: dir) }
    }

    @Test func finishNeedsFullyInstalledManifest() throws {
        let home = try TempHome()
        let steam = steam(home)
        let plan = try steam.plan(appid: 77)
        let lower = plan.target.deletingLastPathComponent().appendingPathComponent("some game/steamapps", isDirectory: true)
        try FileManager.default.createDirectory(at: lower, withIntermediateDirectories: true)
        try Data(SteamTests.acf(appid: 77, name: "Some Game", flags: 6).utf8).write(to: lower.appendingPathComponent("appmanifest_77.acf"))
        #expect(steam.finishDownload(plan).manifest == nil)
        try Data(SteamTests.acf(appid: 77, name: "Some Game", flags: 4).utf8).write(to: lower.appendingPathComponent("appmanifest_77.acf"))
        let done = steam.finishDownload(plan)
        #expect(done.manifest?.name == "Some Game")
        #expect(done.dir.lastPathComponent == "Some Game")
    }

    @Test func lineReaderSplitsCarriageReturns() throws {
        let home = try TempHome()
        let file = home.url.appendingPathComponent("out.log")
        try Data("a\r\nb\rc".utf8).write(to: file)
        let reader = LineReader(url: file)
        #expect(reader.readLines() == ["a", "b"])
        #expect(reader.pending == "c")
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        handle.write(Data("d\n".utf8))
        try handle.close()
        #expect(reader.readLines() == ["cd"])
        #expect(reader.flush() == nil)
    }

    @Test func runLoggedStreamsLinesAndExitCode() throws {
        let home = try TempHome()
        try installFakeSteamCMD(home, body: """
        echo "Logging in using cached credentials."
        printf ' Update state (0x61) downloading, progress: 50.00 (5 / 10)\\r'
        echo "Success!"
        exit 3
        """)
        let lines = LockedValue<[String]>([])
        let log = home.url.appendingPathComponent("logs/get.log")
        let result = try steam(home, runner: LiveProcessRunner(scratchDirectory: home.paths.tmpDir))
            .runLogged(["+quit"], log: log, pollInterval: 0.05) { line in lines.set(lines.get() + [line]) }
        #expect(result == .exited(3))
        #expect(lines.get() == ["Logging in using cached credentials.", "Update state (0x61) downloading, progress: 50.00 (5 / 10)", "Success!"])
        #expect(FileOps.exists(log))
    }

    @Test func runLoggedStopsAtPasswordPrompt() throws {
        let home = try TempHome()
        // 줄바꿈 없는 프롬프트를 내고 입력을 기다리는 척한다
        try installFakeSteamCMD(home, body: "printf 'password: '\nsleep 30")
        let started = Date()
        let result = try steam(home, runner: LiveProcessRunner(scratchDirectory: home.paths.tmpDir))
            .runLogged(["+login", "me"], log: home.url.appendingPathComponent("get.log"), pollInterval: 0.05) { _ in }
        guard case .needsLogin = result else {
            Issue.record("needsLogin이 아님: \(result)")
            return
        }
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test func runLoggedCancels() throws {
        let home = try TempHome()
        try installFakeSteamCMD(home, body: "echo start\nsleep 30")
        let cancel = SteamCancel()
        Thread.detachNewThread { usleep(300_000); cancel.cancel() }
        let started = Date()
        let result = try steam(home, runner: LiveProcessRunner(scratchDirectory: home.paths.tmpDir))
            .runLogged(["+quit"], log: home.url.appendingPathComponent("get.log"), cancel: cancel, pollInterval: 0.05) { _ in }
        #expect(result == .cancelled)
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test func loginScriptQuotesPathAndKeepsPasswordOut() throws {
        let home = try TempHome()
        let script = try steam(home).loginScript(account: "my_acc")
        #expect(script.hasPrefix("#!/bin/zsh\n"))
        #expect(script.contains("cd '\(home.paths.steamcmdDir.path)'"))
        #expect(script.contains("./steamcmd.sh +login my_acc +quit"))
        #expect(throws: TequilaError.self) { try steam(home).loginScript(account: "a; rm -rf ~") }
        #expect(SteamCMD.shellQuote("it's") == #"'it'\''s'"#)
    }
}
