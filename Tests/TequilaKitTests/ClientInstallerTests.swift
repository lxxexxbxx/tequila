import CryptoKit
import Foundation
import Testing
@testable import TequilaKit

@Suite("클라이언트 설치 (STOVE)")
struct ClientInstallerTests {
    static let file = Data("setup".utf8)
    static let sha = SHA256.hash(data: file).map { String(format: "%02x", $0) }.joined()

    /// 확인한 설치 파일이 `file`인 가짜 STOVE
    static func client(sha256: String = sha, size: Int64 = Int64(file.count)) -> ClientApp {
        var setup = ClientApp.stove.setup!
        setup.sha256 = sha256
        setup.size = size
        setup.bottle = "jp"
        return ClientApp(id: "stove", name: "STOVE", exe: ClientApp.stove.exe, processPaths: ClientApp.stove.processPaths, setup: setup)
    }

    /// 설치 파일을 돌리면 STOVE.exe가, 부트스트래퍼를 돌리면 WebView2가 생긴다
    static func runner(_ home: TempHome, setupWorks: Bool = true, webView2Works: Bool = true) -> FakeProcessRunner {
        let fake = FakeProcessRunner(), paths = home.paths
        fake.responder = { request in
            if setupWorks, request.arguments.contains(where: { $0.hasSuffix("STOVESetup.exe") }) {
                try? makeTree(paths.prefixDir("jp"), ["drive_c/ProgramData/Smilegate/STOVE/STOVE.exe": ""])
            }
            if webView2Works, request.arguments.contains("/silent") {
                try? makeTree(paths.prefixDir("jp"), ["drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application/143.0.1/msedgewebview2.exe": ""])
            }
            return nil
        }
        return fake
    }

    static func installer(_ home: TempHome, _ fake: FakeProcessRunner, client: ClientApp = client(), downloads: Counter = Counter(), macOS: Int = 27) throws -> ClientInstaller {
        var installer = try ClientInstaller(client: client, paths: home.paths, runner: fake, macOSMajor: macOS) { _, target, _ in
            downloads.add()
            try file.write(to: target)
        }
        installer.settleTime = 0
        return installer
    }

    final class Counter: @unchecked Sendable {
        private(set) var count = 0
        func add() { count += 1 }
    }

    /// DXVK까지 준비된 보틀 jp와 받아 둔 WebView2 부트스트래퍼
    static func makeHome() throws -> TempHome {
        let home = try KosmicKrispTests.makeHome()
        try makeTree(home.paths.downloadsDir, [WebView2Installer.bootstrapperName: "x"])
        var bottle = try BottleStore(paths: home.paths).load("jp")
        bottle.locale = nil
        try BottleStore(paths: home.paths).save(bottle)
        return home
    }

    private func runs(_ fake: FakeProcessRunner) -> [ProcessRequest] {
        fake.requests.filter { $0.arguments.contains { $0.hasSuffix("STOVESetup.exe") } }
    }

    @Test func dllsAreSetBeforeTheSetupRuns() throws {
        let home = try Self.makeHome(), fake = Self.runner(home)
        try Self.installer(home, fake).install(acceptDifferentFile: { _ in false })
        let env = try #require(runs(fake).first?.environment)
        for dll in ["concrt140", "msvcp140", "msvcp140_1", "vcruntime140", "vcruntime140_1"] {
            #expect(env["WINEDLLOVERRIDES"]?.contains("\(dll)=n,b") == true)
        }
        #expect(env["LC_ALL"] == "ko_KR.UTF-8")
        let bottle = try BottleStore(paths: home.paths).load("jp")
        #expect(bottle.renderer == .dxvk && bottle.kosmicKrispVersion != nil && bottle.locale == "ko_KR.UTF-8")
        #expect(ClientApp.stove.isInstalled(in: "jp", paths: home.paths))
        #expect(WebView2Installer.installedVersion(prefix: home.paths.prefixDir("jp")) != nil)
    }

    @Test func existingSettingsAreKept() throws {
        let home = try Self.makeHome(), fake = Self.runner(home)
        var bottle = try BottleStore(paths: home.paths).load("jp")
        bottle.locale = "ja_JP.UTF-8"
        bottle.dllOverrides = ["msvcp140": "b", "x": "n"]
        try BottleStore(paths: home.paths).save(bottle)
        try Self.installer(home, fake).install(acceptDifferentFile: { _ in false })
        let after = try BottleStore(paths: home.paths).load("jp")
        #expect(after.locale == "ja_JP.UTF-8" && after.dllOverrides["msvcp140"] == "b" && after.dllOverrides["x"] == "n" && after.dllOverrides["concrt140"] == "n,b")
    }

    @Test func resumesAfterFailure() throws {
        let home = try Self.makeHome(), downloads = Counter()
        let failing = Self.runner(home, webView2Works: false)
        #expect(throws: TequilaError.self) { try Self.installer(home, failing, downloads: downloads).install(acceptDifferentFile: { _ in false }) }
        #expect(ClientApp.stove.isInstalled(in: "jp", paths: home.paths))

        let again = Self.runner(home)
        try Self.installer(home, again, downloads: downloads).install(acceptDifferentFile: { _ in false })
        #expect(runs(again).isEmpty && downloads.count == 1)
        #expect(WebView2Installer.installedVersion(prefix: home.paths.prefixDir("jp")) != nil)
    }

    /// STOVE까지만 되고 WebView2가 빠지면 STOVE는 말없이 꺼진다. 이어서 할 길이 남아 있어야 한다
    @Test func unfinishedUntilWebView2IsThere() throws {
        let home = try Self.makeHome()
        #expect(try !Self.installer(home, Self.runner(home)).isFinished)
        #expect(throws: TequilaError.self) { try Self.installer(home, Self.runner(home, webView2Works: false)).install(acceptDifferentFile: { _ in false }) }
        #expect(try !Self.installer(home, Self.runner(home)).isFinished)
        try Self.installer(home, Self.runner(home)).install(acceptDifferentFile: { _ in false })
        #expect(try Self.installer(home, Self.runner(home)).isFinished)
    }

    /// 켜져 있는 STOVE를 두면 WebView2 설치가 끝나지 않는다
    @Test func resumingStopsTheBottleBeforeWebView2() throws {
        let home = try Self.makeHome()
        #expect(throws: TequilaError.self) { try Self.installer(home, Self.runner(home, webView2Works: false)).install(acceptDifferentFile: { _ in false }) }
        let again = Self.runner(home)
        try Self.installer(home, again).install(acceptDifferentFile: { _ in false })
        let stop = try #require(again.requests.firstIndex { $0.arguments == ["-k"] })
        let install = try #require(again.requests.firstIndex { $0.arguments.contains("/silent") })
        #expect(stop < install)
        // 다 끝난 뒤에는 끄지 않는다
        let done = Self.runner(home)
        try Self.installer(home, done).install(acceptDifferentFile: { _ in false })
        #expect(!done.requests.contains { $0.arguments == ["-k"] })
    }

    @Test func setupThatInstallsNothingIsAFailure() throws {
        let home = try Self.makeHome(), downloads = Counter()
        #expect(throws: TequilaError.self) {
            try Self.installer(home, Self.runner(home, setupWorks: false), downloads: downloads).install(acceptDifferentFile: { _ in false })
        }
        // 받은 파일은 멀쩡하니 다시 받지 않는다
        try Self.installer(home, Self.runner(home), downloads: downloads).install(acceptDifferentFile: { _ in false })
        #expect(downloads.count == 1)
    }

    @Test func differentFileAsksFirst() throws {
        let home = try Self.makeHome(), fake = Self.runner(home), downloads = Counter()
        let changed = Self.client(sha256: String(repeating: "0", count: 64))
        let error = #expect(throws: TequilaError.self) {
            try Self.installer(home, fake, client: changed, downloads: downloads).install(acceptDifferentFile: { _ in false })
        }
        #expect(error?.message.contains("확인한 설치 파일과 다릅니다") == true)
        #expect(runs(fake).isEmpty)
        try Self.installer(home, fake, client: changed, downloads: downloads).install(acceptDifferentFile: { _ in true })
        #expect(runs(fake).count == 1 && downloads.count == 2)
    }

    /// 받다 만 파일이 캐시에 있으면 버리고 새로 받는다
    @Test func partialFileIsNotRun() throws {
        let home = try Self.makeHome(), fake = Self.runner(home), downloads = Counter()
        try makeTree(home.paths.downloadsDir, ["STOVESetup.exe": "set"])
        try Self.installer(home, fake, downloads: downloads).install(acceptDifferentFile: { _ in false })
        #expect(downloads.count == 1)
        #expect(try Data(contentsOf: home.paths.downloadsDir.appendingPathComponent("STOVESetup.exe")) == Self.file)
    }

    @Test func olderMacOSStopsBeforeAnything() throws {
        let home = try Self.makeHome(), fake = Self.runner(home)
        #expect(throws: TequilaError.self) { try Self.installer(home, fake, macOS: 25).install(acceptDifferentFile: { _ in true }) }
        #expect(fake.requests.isEmpty)
    }

    @Test func listsWhatWillBeDownloaded() throws {
        let home = try TempHome()
        let list = try ClientInstaller(client: .stove, paths: home.paths, runner: FakeProcessRunner(), macOSMajor: 27).downloads()
        #expect(list.map(\.size) == [69_576_248, nil, 28_386_167, 2_330_212])
        #expect(list.allSatisfy { !$0.downloaded })
        let ready = try Self.makeHome()
        #expect(try Self.installer(ready, Self.runner(ready)).downloads().map(\.downloaded) == [false, false, true, true])
    }

    @Test func stoveSetupIsTheVerifiedOne() throws {
        let setup = try #require(ClientApp.stove.setup)
        #expect(setup.url.absoluteString == "https://sgs-live-dl.game.playstove.com/game/lcs/STOVESetup.exe")
        #expect(setup.sha256 == "8601472b811706591d0bb34c402c38488db8844f8d15e3d8540ae530bfe1daa1" && setup.bottle == "stove")
    }
}
