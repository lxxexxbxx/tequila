import Foundation
import Testing
@testable import TequilaKit

@Suite("보틀 안 Steam 클라이언트 상태")
struct SteamClientTests {
    static func stamp(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return "[\(f.string(from: date))]"
    }

    /// steam 보틀에 steam.exe를 만들고 lsof 결과를 `running`으로 정하는 가짜 runner
    final class Fixture: @unchecked Sendable {
        let home: TempHome
        let runner = FakeProcessRunner()
        var running = false
        let client: SteamClient

        init() throws {
            home = try TempHome()
            client = SteamClient(bottle: "steam", paths: home.paths, runner: runner)
            try FileManager.default.createDirectory(at: client.directory.appendingPathComponent("logs"), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: client.exe.path, contents: Data())
            runner.responder = { [unowned self] request in
                guard request.executable == "/usr/sbin/lsof" else { return nil }
                return self.running ? ProcessResult(exitCode: 0, stdout: "p321\nftxt\np100\nf29\n") : ProcessResult(exitCode: 1)
            }
        }

        func writeLog(_ lines: [String]) throws {
            try (lines.joined(separator: "\n") + "\n").write(to: client.loginLog, atomically: true, encoding: .utf8)
        }
    }

    @Test func loginStateReadsOnlyTheLastSession() {
        let log = """
        [2026-12-07 22:50:00] Client version: 1794536281
        [2026-12-07 22:57:34] [ WaitingForLibraryReady ] SetLoginState: Success - OK
        [2026-12-07 23:16:19] [ Success ] UI Request: restart to login screen
        [2026-12-07 23:16:31] Client version: 1794536281
        [2026-12-07 23:16:31] [ None ] SetLoginState: WaitingForCredentials - OK
        [2026-12-07 23:17:42] [ WaitingForCredentials ] Received logon failure response
        """
        #expect(SteamClient.loginState(in: log) == "WaitingForCredentials")
        // 실제 Steam 로그는 CRLF
        #expect(SteamClient.loginState(in: log.replacingOccurrences(of: "\n", with: "\r\n")) == "WaitingForCredentials")
        #expect(SteamClient.loginState(in: "[2026-12-07 23:16:31] Client version: 1\n") == nil)
        #expect(SteamClient.loginState(in: "") == nil)
    }

    @Test func loginStateIgnoresSessionsBeforeSteamWasStarted() {
        let old = "\(Self.stamp(Date().addingTimeInterval(-600))) Client version: 1\n[x] [ A ] SetLoginState: Success - OK\n"
        #expect(SteamClient.loginState(in: old) == "Success")
        #expect(SteamClient.loginState(in: old, since: Date()) == nil)
    }

    @Test func statusFollowsProcessAndLog() throws {
        let f = try Fixture()
        #expect(f.client.status() == .notRunning)
        f.running = true
        #expect(f.client.status() == .loggingIn(nil))
        try f.writeLog(["\(Self.stamp()) Client version: 1", "\(Self.stamp()) [ None ] SetLoginState: WaitingForNetwork - OK"])
        #expect(f.client.status() == .loggingIn("WaitingForNetwork"))
        try f.writeLog(["\(Self.stamp()) Client version: 1", "\(Self.stamp()) [ X ] SetLoginState: Success - OK"])
        #expect(f.client.status() == .ready)
        #expect(f.runner.requests.last?.arguments == ["-Fpf", "--", f.client.exe.path])
        let other = SteamClient(bottle: "jp", paths: f.home.paths, runner: f.runner)
        #expect(other.status() == .notInstalled)
    }

    @Test func needsClientForSteamGamesOnly() throws {
        let f = try Fixture()
        let games = f.home.paths.gamesDir.appendingPathComponent("steam/Ready or Not")
        let exeDir = games.appendingPathComponent("ReadyOrNot/Binaries/Win64")
        try FileManager.default.createDirectory(at: exeDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: games.appendingPathComponent("steamapps"), withIntermediateDirectories: true)
        let exe = games.appendingPathComponent("ReadyOrNot.exe").path
        let game = GameProfile(id: "ron", bottle: "steam", exe: exe)
        // 매니페스트가 없으면 Steam 게임으로 보지 않는다
        #expect(!SteamClient.needsClient(game, paths: f.home.paths))
        FileManager.default.createFile(atPath: games.appendingPathComponent("steamapps/appmanifest_1144200.acf").path, contents: Data())
        #expect(SteamClient.needsClient(game, paths: f.home.paths))
        // 하위 폴더의 exe도 위로 올라가며 찾는다
        #expect(SteamClient.needsClient(GameProfile(id: "x", bottle: "steam", exe: exeDir.appendingPathComponent("a.exe").path), paths: f.home.paths))
        // 보틀에 Steam이 없거나, NW.js로 돌리거나, Steam 자체면 아니다
        #expect(!SteamClient.needsClient(GameProfile(id: "ron", bottle: "jp", exe: exe), paths: f.home.paths))
        #expect(!SteamClient.needsClient(GameProfile(id: "ron", bottle: "steam", exe: exe, launcher: .nwjs), paths: f.home.paths))
        #expect(!SteamClient.needsClient(GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe), paths: f.home.paths))
        // steam_appid.txt만 있는 게임
        let other = f.home.paths.gamesDir.appendingPathComponent("other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: other.appendingPathComponent("steam_appid.txt").path, contents: Data("480".utf8))
        #expect(SteamClient.needsClient(GameProfile(id: "o", bottle: "steam", exe: other.appendingPathComponent("g.exe").path), paths: f.home.paths))
    }

    @Test func launchProfilePrefersRegisteredSteam() {
        let client = SteamClient(bottle: "steam", paths: Paths(home: URL(fileURLWithPath: "/tmp/x")), runner: FakeProcessRunner())
        let registered = GameProfile(id: "my-steam", bottle: "steam", exe: SteamClient.windowsExe, args: ["-cef-enable-debugging"])
        #expect(client.launchProfile(among: [GameProfile(id: "s", bottle: "jp", exe: SteamClient.windowsExe), registered]) == registered)
        let fallback = client.launchProfile(among: [])
        #expect(fallback.exe == SteamClient.windowsExe && fallback.args == SteamClient.defaultArguments && fallback.bottle == "steam")
    }

    @Test func prepareStartsSteamAndWaitsForThisSession() throws {
        let f = try Fixture()
        // 지난 세션은 Success였다 — 새로 켠 Steam이 이것으로 준비됐다고 보면 안 된다
        try f.writeLog(["\(Self.stamp(Date().addingTimeInterval(-3600))) Client version: 1", "[x] [ A ] SetLoginState: Success - OK"])
        var started: [GameProfile] = []
        var seen: [SteamClient.Status] = []
        let ready = try f.client.prepare(
            among: [], timeout: 5, pollInterval: 0.01,
            start: { profile in
                started.append(profile)
                f.running = true
            },
            onChange: { status in
                seen.append(status)
                if status == .loggingIn(nil) {
                    try? f.writeLog(["\(Self.stamp()) Client version: 1", "\(Self.stamp()) [ X ] SetLoginState: Success - OK"])
                }
            }
        )
        #expect(ready)
        #expect(started.map(\.exe) == [SteamClient.windowsExe])
        #expect(seen == [.notRunning, .loggingIn(nil), .ready])
    }

    @Test func prepareReturnsImmediatelyWhenReadyOrWithoutSteam() throws {
        let f = try Fixture()
        f.running = true
        try f.writeLog(["\(Self.stamp()) Client version: 1", "\(Self.stamp()) [ X ] SetLoginState: Success - OK"])
        #expect(try f.client.prepare(among: [], start: { _ in Issue.record("켜면 안 된다") }))
        let none = SteamClient(bottle: "jp", paths: f.home.paths, runner: f.runner)
        #expect(try none.prepare(among: [], start: { _ in Issue.record("켜면 안 된다") }))
    }

    @Test func prepareGivesUpAfterTimeoutOrCancel() throws {
        let f = try Fixture()
        f.running = true
        try f.writeLog(["\(Self.stamp()) Client version: 1", "\(Self.stamp()) [ None ] SetLoginState: WaitingForCredentials - OK"])
        #expect(throws: TequilaError.self) {
            try f.client.prepare(among: [], timeout: 0.05, pollInterval: 0.01, start: { _ in })
        }
        let cancel = SteamCancel()
        cancel.cancel()
        #expect(try !f.client.prepare(among: [], timeout: 5, pollInterval: 0.01, cancel: cancel, start: { _ in }))
    }

    @Test func prepareFailsWhenSteamNeverAppears() throws {
        let f = try Fixture()
        // 켰는데 프로세스가 끝내 안 보이면(유예 시간 뒤) 포기한다
        #expect(throws: TequilaError.self) {
            try f.client.prepare(among: [], timeout: 0.1, pollInterval: 0.01, start: { _ in })
        }
    }
}
