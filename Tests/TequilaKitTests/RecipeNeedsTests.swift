import Foundation
import Testing
@testable import TequilaKit

@Suite("레시피에 필요한 것 확인")
struct RecipeNeedsTests {
    static func recipe(_ needs: [String: Any]) throws -> Recipe {
        try Recipe.parse(RecipeTests.minimal { $0["needs"] = needs })
    }

    static func check(_ needs: [String: Any], home: TempHome, accepted: String? = nil, macOS: Int = 27, _ change: (inout BottleConfig) -> Void = { _ in }) throws -> RecipeCheck {
        var bottle = BottleConfig(name: "jp")
        change(&bottle)
        return RecipeNeeds(paths: home.paths, macOSMajor: macOS).check(try recipe(needs), bottle: bottle, accepted: accepted)
    }

    @Test func kosmicKrisp() throws {
        let needs = ["kosmicKrisp": "20261128_1"]
        #expect(try Self.check(needs, home: MesaTests.makeHome()).isReady)
        let missing = try Self.check(needs, home: TempHome()).missing
        #expect(missing.map(\.kind) == [.kosmicKrisp])
        #expect(missing.first?.restartsBottle == false && missing.first?.downloadSize == 2_330_212 && missing.first?.downloaded == false)
    }

    @Test func otherKosmicKrispIsOnlyMentioned() throws {
        let check = try Self.check(["kosmicKrisp": "20250101"], home: MesaTests.makeHome())
        #expect(check.isReady && check.remarks == ["확인한 판은 KosmicKrisp 20250101, 지금은 20261128_1입니다"])
    }

    @Test func dxvk() throws {
        let home = try MesaTests.makeHome(), needs = ["dxvk": "3.2-gplasync"]
        let ready: (inout BottleConfig) -> Void = { $0.renderer = .dxvk; $0.dxvkVersion = "3.2-gplasync"; $0.kosmicKrispVersion = "20261128_1" }
        #expect(try Self.check(needs, home: home, ready).isReady)
        let missing = try Self.check(needs, home: home).missing
        #expect(missing.map(\.kind) == [.dxvk] && missing[0].restartsBottle && missing[0].downloadSize == 28_395_572)
        // MoltenVK 위의 옛 DXVK나, 드라이버 파일이 사라진 보틀은 갖춰진 것이 아니다
        #expect(try Self.check(needs, home: home) { $0.renderer = .dxvk; $0.dxvkVersion = "1.10.3" }.missing.map(\.kind) == [.dxvk])
        #expect(try Self.check(needs, home: home) { ready(&$0); $0.kosmicKrispVersion = "20250101" }.missing.map(\.kind) == [.dxvk])
    }

    @Test func differentDXVKIsARecommendationAskedOnce() throws {
        let home = try MesaTests.makeHome(), needs = ["dxvk": "3.2-gplasync"]
        let other: (inout BottleConfig) -> Void = { $0.renderer = .dxvk; $0.dxvkVersion = "3.2"; $0.kosmicKrispVersion = "20261128_1" }
        let check = try Self.check(needs, home: home, other)
        #expect(check.isReady && check.differentDXVK == .init(current: "3.2", verified: "3.2-gplasync"))
        #expect(try Self.check(needs, home: home, accepted: "3.2", other).differentDXVK == nil)
        // 그 뒤에 판이 또 바뀌면 다시 묻는다
        #expect(try Self.check(needs, home: home, accepted: "3.1", other).differentDXVK != nil)
    }

    /// 지운 게임은 이름을 대지 않는다
    @Test func impactNamesOnlyInstalledGames() throws {
        let home = try MesaTests.makeHome()
        var bottle = BottleConfig(name: "imp")
        bottle.kosmicKrispVersion = nil
        try BottleStore(paths: home.paths).save(bottle)
        let games = ["a", "b", "c"].map { GameProfile(id: $0, title: $0.uppercased(), bottle: "imp", exe: "C:\\\($0)\\\($0).exe") }
        for game in games { try GameStore(paths: home.paths).add(game) }
        for id in ["a", "b"] {
            let exe = RecipeScanner.hostPath("C:\\\(id)\\\(id).exe", bottle: "imp", paths: home.paths)
            try FileManager.default.createDirectory(at: exe.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: exe)
        }
        let needs = RecipeNeeds(paths: home.paths, macOSMajor: 27)
        let check = needs.check(try Self.recipe(["dxvk": "3.2-gplasync"]), bottle: bottle, accepted: nil)
        #expect(needs.impact(of: check, on: games[0]) == ["imp 보틀의 다른 게임에도 적용됩니다: B"])
    }

    @Test func mesa() throws {
        let home = try MesaTests.makeHome(), needs = ["mesa": "26.3.1"]
        #expect(try Self.check(needs, home: home) { $0.mesaVersion = "26.3.1" } == RecipeCheck())
        let other = try Self.check(needs, home: home) { $0.mesaVersion = "26.2.0" }
        #expect(other.isReady && other.remarks.count == 1)
        let missing = try Self.check(needs, home: home).missing
        #expect(missing.map(\.kind) == [.mesa] && missing[0].restartsBottle && missing[0].downloaded)
        #expect(try Self.check(needs, home: TempHome()).missing.first?.downloaded == false)
    }

    @Test func webView2() throws {
        let home = try MesaTests.makeHome(), needs = ["webView2": true]
        #expect(try Self.check(needs, home: home).missing.map(\.kind) == [.webView2])
        try makeTree(home.paths.prefixDir("jp"), ["drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application/143.0.1/msedgewebview2.exe": ""])
        #expect(try Self.check(needs, home: home).isReady)
    }

    @Test func userLocaleAndDllAreKept() throws {
        let home = try MesaTests.makeHome()
        let needs: [String: Any] = ["locale": "ko_KR.UTF-8", "dllOverrides": ["msvcp140": "n,b", "concrt140": "n,b"]]
        #expect(try Self.check(needs, home: home).missing.map(\.kind) == [.locale, .dll])
        #expect(try Self.check(needs, home: home) { $0.locale = "ko_KR.UTF-8"; $0.dllOverrides = ["MSVCP140.dll": "n, b", "concrt140": "n,b"] } == RecipeCheck())
        let other = try Self.check(needs, home: home) { $0.locale = "ja_JP.UTF-8"; $0.dllOverrides = ["msvcp140": "b", "concrt140": "n,b"] }
        #expect(other.isReady && other.remarks.count == 2)
    }

    @Test func olderMacOS() throws {
        let check = try Self.check(["minimumMacOS": 26], home: TempHome(), macOS: 25)
        #expect(check.unsupportedMacOS == 26 && !check.isReady)
    }

    @Test func gameCheckFollowsTheSwitch() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installRoN(home)
        let sync = RecipeSync(paths: home.paths, macOSMajor: 27), needs = RecipeNeeds(paths: home.paths, macOSMajor: 27)
        try sync.run()
        let game = try GameStore(paths: home.paths).get("ready-or-not")
        #expect(try needs.check(game)?.check.missing.map(\.kind) == [.dxvk])
        try sync.disable("ready-or-not")
        #expect(try needs.check(game) == nil)
        try sync.enable("ready-or-not")
        try FileManager.default.removeItem(at: home.paths.recipesDir)
        #expect(throws: TequilaError.self) { try needs.check(game) }
    }
}

@Suite("레시피에 필요한 것 준비")
struct RecipePreparerTests {
    static var chaos: [String: Any] {
        ["kosmicKrisp": "20261128_1", "mesa": "26.3.1", "webView2": true, "locale": "ko_KR.UTF-8", "dllOverrides": ["msvcp140": "n,b", "concrt140": "n,b"]]
    }

    /// 돌고 있는 프로세스와 WebView2 설치를 흉내 낸다. processes: 명령 → 그 프로세스가 연 보틀
    static func runner(_ home: TempHome, processes: [(command: String, bottle: String?)] = [], webView2Works: Bool = true) -> FakeProcessRunner {
        let fake = FakeProcessRunner()
        let paths = home.paths
        fake.responder = { request in
            if request.executable == "/bin/ps" {
                return ProcessResult(exitCode: 0, stdout: processes.enumerated().map { "  \($0.offset + 100) \($0.element.command)" }.joined(separator: "\n"))
            }
            if request.executable == "/usr/sbin/lsof", let flag = request.arguments.firstIndex(of: "-p"), let pid = Int(request.arguments[flag + 1]) {
                return ProcessResult(exitCode: 0, stdout: "p\(pid)\n" + (processes[pid - 100].bottle.map { "fcwd\nn\(paths.prefixDir($0).path)/drive_c/x\n" } ?? ""))
            }
            if webView2Works, request.arguments.contains("/silent") {
                try? makeTree(paths.prefixDir("jp"), ["drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application/143.0.1/msedgewebview2.exe": ""])
            }
            return nil
        }
        return fake
    }

    static func makeHome() throws -> TempHome {
        let home = try MesaTests.makeHome()
        try makeTree(home.paths.downloadsDir, [WebView2Installer.bootstrapperName: "x"])
        return home
    }

    @Test func preparesEverythingThatIsMissing() throws {
        let home = try Self.makeHome(), fake = Self.runner(home)
        let recipe = try RecipeNeedsTests.recipe(Self.chaos)
        var bottle = try BottleStore(paths: home.paths).load("jp")
        bottle.locale = nil
        bottle.dllOverrides = ["concrt140": "b", "other": "n"]
        try BottleStore(paths: home.paths).save(bottle)

        try RecipePreparer(paths: home.paths, runner: fake).prepare(recipe, bottle: "jp")
        let after = try BottleStore(paths: home.paths).load("jp")
        #expect(after.locale == "ko_KR.UTF-8" && after.mesaVersion == "26.3.1")
        #expect(after.dllOverrides == ["concrt140": "b", "other": "n", "msvcp140": "n,b"])
        #expect(RecipeNeeds(paths: home.paths, macOSMajor: 27).check(recipe, bottle: after, accepted: nil).isReady)
        // 보틀을 끈 다음에 설치 프로그램을 돌린다
        let stop = try #require(fake.requests.firstIndex { $0.arguments == ["-k"] })
        let install = try #require(fake.requests.firstIndex { $0.arguments.contains("/silent") })
        #expect(stop < install)
        #expect(fake.requests[install].environment?["LC_ALL"] == "ko_KR.UTF-8")
    }

    @Test func resumesAfterAFailure() throws {
        let home = try Self.makeHome()
        let recipe = try RecipeNeedsTests.recipe(Self.chaos)
        #expect(throws: TequilaError.self) {
            try RecipePreparer(paths: home.paths, runner: Self.runner(home, webView2Works: false)).prepare(recipe, bottle: "jp")
        }
        let bottle = try BottleStore(paths: home.paths).load("jp")
        #expect(bottle.mesaVersion == "26.3.1")
        #expect(RecipeNeeds(paths: home.paths, macOSMajor: 27).check(recipe, bottle: bottle, accepted: nil).missing.map(\.kind) == [.webView2])
        try RecipePreparer(paths: home.paths, runner: Self.runner(home)).prepare(recipe, bottle: "jp")
    }

    @Test func nothingMissingTouchesNothing() throws {
        let home = try Self.makeHome(), fake = Self.runner(home, processes: [(#"C:\Games\Game.exe"#, "jp")])
        try RecipePreparer(paths: home.paths, runner: fake).prepare(try RecipeNeedsTests.recipe(["kosmicKrisp": "20261128_1"]), bottle: "jp")
        #expect(fake.requests.isEmpty)
    }

    /// Steam의 플레이로 켜서 앱이 모르는 게임이 돌고 있어도 보틀을 끄지 않는다
    @Test func gameStartedBySteamBlocks() throws {
        let home = try Self.makeHome()
        let fake = Self.runner(home, processes: [(RecipeHome.ronExe + " -x", "jp")])
        let error = #expect(throws: TequilaError.self) {
            try RecipePreparer(paths: home.paths, runner: fake).prepare(try RecipeNeedsTests.recipe(Self.chaos), bottle: "jp")
        }
        #expect(error?.message.contains("ReadyOrNot.exe") == true)
        #expect(!fake.requests.contains { $0.arguments == ["-k"] })
        #expect(try BottleStore(paths: home.paths).load("jp").mesaVersion == nil)
    }

    /// steamcmd로 받은 게임은 ~/games/steam 아래에 있다. Steam 자신으로 보고 끄면 안 된다
    @Test(arguments: [#"Z:\Users\me\games\steam\Ready or Not\ReadyOrNot.exe"#, #"D:\Steam\Game\Game.exe"#])
    func gamesInAFolderNamedSteamCount(exe: String) throws {
        let home = try Self.makeHome(), fake = Self.runner(home, processes: [(exe + " -x", "jp")])
        #expect(throws: TequilaError.self) {
            try RecipePreparer(paths: home.paths, runner: fake).prepare(try RecipeNeedsTests.recipe(Self.chaos), bottle: "jp")
        }
        #expect(!fake.requests.contains { $0.arguments == ["-k"] })
    }

    @Test func onlyThisBottlesGamesCount() throws {
        let home = try Self.makeHome()
        let fake = Self.runner(home, processes: [
            (RecipeHome.ronExe, "steam"),
            (#"C:\windows\system32\services.exe"#, "jp"),
            (#"C:\Program Files (x86)\Steam\steam.exe -silent"#, "jp"),
            (#"C:\Program Files (x86)\Steam\bin\cef\cef.win64\steamwebhelper.exe --x"#, "jp"),
            (#"C:\Program Files (x86)\Common Files\Steam\steamservice.exe /RunAsService"#, "jp"),
            (#"C:\ProgramData\Smilegate\STOVE\STOVE.exe"#, "jp"),
            (#"C:\Program Files (x86)\Microsoft\EdgeUpdate\MicrosoftEdgeUpdate.exe /c"#, "jp"),
            (#"C:\Program Files (x86)\Steam\steamapps\common\Ready Or Not\CrashReporter.exe"#, "jp"),
            ("/usr/bin/vim Game.exe", "jp"),
        ])
        #expect(try BottleActivity(paths: home.paths, runner: fake).games(in: "jp") == [])
        // 어느 보틀인지 모르는 게임은 이 보틀의 것일 수 있다
        let unknown = Self.runner(home, processes: [(#"D:\My Game\Game.exe"#, nil)])
        #expect(try BottleActivity(paths: home.paths, runner: unknown).games(in: "jp") == ["Game.exe"])
    }

    @Test func stopAsksSteamFirst() throws {
        let home = try Self.makeHome()
        try makeTree(RecipeHome.steam(home), ["steam.exe": ""])
        let fake = FakeProcessRunner()
        fake.responder = { [unowned fake] request in
            guard request.executable == "/usr/sbin/lsof" else { return nil }
            let asked = fake.requests.contains { $0.arguments.contains("-shutdown") }
            return ProcessResult(exitCode: 0, stdout: asked ? "" : "p1\nftxt\n")
        }
        #expect(try BottleActivity(paths: home.paths, runner: fake).stop("jp") == .init(steam: true, clients: []))
        let shutdown = try #require(fake.requests.firstIndex { $0.arguments.contains("-shutdown") })
        let kill = try #require(fake.requests.firstIndex { $0.arguments == ["-k"] })
        #expect(shutdown < kill)
    }

    /// 준비가 끝난 뒤 다시 켜 줄 수 있게, 켜져 있던 클라이언트를 알려 준다
    @Test func stopReportsRunningClients() throws {
        let home = try Self.makeHome()
        let fake = Self.runner(home, processes: [
            (#"C:\ProgramData\Smilegate\STOVE\STOVE.exe"#, "jp"), (#"C:\ProgramData\Smilegate\STOVE\Etc\cef_x64\StoveCefHelper.exe --x"#, "jp"),
        ])
        #expect(try BottleActivity(paths: home.paths, runner: fake).stop("jp") == .init(steam: false, clients: [.stove]))
        let other = Self.runner(home, processes: [(#"C:\ProgramData\Smilegate\STOVE\STOVE.exe"#, "steam")])
        #expect(try BottleActivity(paths: home.paths, runner: other).stop("jp") == .init(steam: false, clients: []))
    }

    @Test func switchingDXVKAlsoChecksForGames() throws {
        let home = try Self.makeHome()
        let blocked = Self.runner(home, processes: [(RecipeHome.ronExe, "jp")])
        #expect(throws: TequilaError.self) { try RecipePreparer(paths: home.paths, runner: blocked).switchDXVK(bottle: "jp", to: "3.2") }
        try RecipePreparer(paths: home.paths, runner: Self.runner(home)).switchDXVK(bottle: "jp", to: "3.2")
        #expect(try BottleStore(paths: home.paths).load("jp").dxvkVersion == "3.2")
    }
}
