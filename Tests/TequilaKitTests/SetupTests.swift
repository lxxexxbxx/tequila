import Foundation
import Testing
@testable import TequilaKit

@Suite("홈 기준 경로")
struct HomePathTests {
    @Test func abbreviate() {
        #expect(HomePath.abbreviate("/Users/me/games/a b/G.exe", home: "/Users/me") == "~/games/a b/G.exe")
        #expect(HomePath.abbreviate("/Users/me", home: "/Users/me/") == "~")
        #expect(HomePath.abbreviate("/Users/meme/x.exe", home: "/Users/me") == "/Users/meme/x.exe")
        #expect(HomePath.abbreviate("/Volumes/ext/x.exe", home: "/Users/me") == "/Volumes/ext/x.exe")
        #expect(HomePath.abbreviate("C:\\Games\\x.exe", home: "/Users/me") == "C:\\Games\\x.exe")
    }

    @Test func expand() {
        #expect(HomePath.expand("~/games/x.exe", home: "/Users/other") == "/Users/other/games/x.exe")
        #expect(HomePath.expand("~", home: "/Users/other/") == "/Users/other")
        #expect(HomePath.expand("~user/x", home: "/Users/other") == "~user/x")
        #expect(HomePath.expand("/abs/x.exe", home: "/Users/other") == "/abs/x.exe")
    }

    @Test func classifyExpandsTildeWithGivenHome() throws {
        let target = try ExecutableTarget.classify("~/games/G.exe", currentDirectory: "/x", homeDirectory: "/Users/other") { _ in true }
        #expect(target.path == "/Users/other/games/G.exe")
    }

    @Test func gameStoreSavesHomeRelativeExe() throws {
        let home = try TempHome()
        let exe = home.paths.gamesDir.appendingPathComponent("RJ1/Game.exe").path
        try GameStore(paths: home.paths).add(GameProfile(id: "rj1", bottle: "jp", exe: exe))
        let raw = try String(contentsOf: home.paths.gamesFile, encoding: .utf8)
        #expect(raw.contains("~/games/RJ1/Game.exe"))
        #expect(!raw.contains(home.url.path))
    }

    @Test func defaultGamesDirIsUnderUserHome() {
        let paths = Paths(home: URL(fileURLWithPath: "/b"), userHome: URL(fileURLWithPath: "/Users/me"))
        #expect(paths.gamesDir.path == "/Users/me/games")
        #expect(paths.setupFile.path == "/Users/me/games/tequila-setup.json")
    }
}

@Suite("설정 파일 (tequila-setup.json)")
struct SetupFileTests {
    @Test func roundTripsAndDefaultsMissingFields() throws {
        let setup = SetupFile(
            defaultRuntime: .init(flavor: .staging, version: "11.23"),
            runtimes: [.init(flavor: .staging, version: "11.23")],
            bottles: [.init(name: "jp", runtime: "staging-11.23", locale: "ja_JP.UTF-8", renderer: .dxvk, dxvkVersion: "v1", japaneseFonts: true)],
            games: [.init(id: "g", bottle: "jp", exe: "~/games/G.exe", args: ["-w"])]
        )
        let data = try JSONEncoder().encode(setup)
        #expect(try JSONDecoder().decode(SetupFile.self, from: data) == setup)

        let minimal = #"{"version":1,"bottles":[{"name":"b"}],"games":[{"id":"x","bottle":"b","exe":"~/x.exe"}]}"#
        let decoded = try JSONDecoder().decode(SetupFile.self, from: Data(minimal.utf8))
        #expect(decoded.runtimes.isEmpty)
        #expect(decoded.bottles[0].renderer == .wined3d)
        #expect(decoded.bottles[0].japaneseFonts == false)
        #expect(decoded.games[0].args.isEmpty)
    }

    @Test func parsesRuntimeID() {
        #expect(SetupFile.parseRuntimeID("staging-11.23") == .init(flavor: .staging, version: "11.23"))
        #expect(SetupFile.parseRuntimeID("devel-10.0") == .init(flavor: .devel, version: "10.0"))
        #expect(SetupFile.parseRuntimeID("nope") == nil)
    }

    @Test func rejectsUnknownVersion() throws {
        let home = try TempHome()
        let url = home.url.appendingPathComponent("s.json")
        try Data(#"{"version":2}"#.utf8).write(to: url)
        #expect(throws: TequilaError.self) { try SetupManager(paths: home.paths, runner: FakeProcessRunner()).load(url) }
    }
}

@Suite("기기 세팅 (export / apply)")
struct SetupManagerTests {
    @Test func snapshotUsesHomeRelativePaths() throws {
        let home = try WineLauncherTests.makeHome()
        let exe = home.paths.gamesDir.appendingPathComponent("G/Game.exe").path
        try GameStore(paths: home.paths).add(GameProfile(id: "g", bottle: "jp", exe: exe, args: ["-x"]))
        let setup = try SetupManager(paths: home.paths, runner: FakeProcessRunner()).snapshot()
        #expect(setup.defaultRuntime == .init(flavor: .staging, version: "11.23"))
        #expect(setup.runtimes == [.init(flavor: .staging, version: "11.23")])
        #expect(setup.bottles.map(\.name) == ["jp"])
        #expect(setup.bottles[0].locale == "ja_JP.UTF-8")
        #expect(setup.games == [.init(id: "g", bottle: "jp", exe: "~/games/G/Game.exe", args: ["-x"])])
    }

    @Test func autoExportOnlyWhenEnabled() throws {
        let home = try WineLauncherTests.makeHome()
        let manager = SetupManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.autoExportIfEnabled()
        #expect(!FileOps.exists(home.paths.setupFile))
        try manager.setAutoExport(true)
        try manager.autoExportIfEnabled()
        #expect(try manager.load(home.paths.setupFile).bottles.map(\.name) == ["jp"])
    }

    @Test func applyUpdatesExistingBottleAndRegistersGames() throws {
        let home = try WineLauncherTests.makeHome()
        let fake = FakeProcessRunner()
        let exeURL = home.paths.gamesDir.appendingPathComponent("G/Game.exe")
        try FileManager.default.createDirectory(at: exeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: exeURL)

        let setup = SetupFile(
            defaultRuntime: .init(flavor: .staging, version: "11.23"),
            runtimes: [.init(flavor: .staging, version: "11.23")],
            bottles: [.init(name: "jp", locale: "ja_JP.UTF-8", env: ["A": "1"])],
            games: [
                .init(id: "g", bottle: "jp", exe: "~/games/G/Game.exe"),
                .init(id: "missing", bottle: "jp", exe: "~/games/Nope/Game.exe"),
                .init(id: "orphan", bottle: "nobottle", exe: "~/games/G/Game.exe"),
            ]
        )
        let warnings = Collector()
        let report = try SetupManager(paths: home.paths, runner: fake)
            .apply(setup, observer: SetupObserver(warning: { warnings.add($0) }))

        #expect(report.installedRuntimes.isEmpty)
        #expect(report.createdBottles.isEmpty)
        #expect(report.updatedBottles == ["jp"])
        #expect(report.addedGames == ["g", "missing"])
        #expect(report.missingGameFiles == ["missing"])
        #expect(warnings.items.count == 2)
        #expect(fake.requests.isEmpty)  // 이미 있는 런타임·보틀이라 프로세스 실행 없음
        #expect(try BottleStore(paths: home.paths).load("jp").env == ["A": "1"])
        let games = try GameStore(paths: home.paths).all()
        #expect(games.map(\.id) == ["g", "missing"])

        // 두 번째 적용은 아무것도 바꾸지 않는다
        let again = try SetupManager(paths: home.paths, runner: fake).apply(setup)
        #expect(again.updatedBottles.isEmpty && again.addedGames.isEmpty && again.updatedGames.isEmpty)
    }

    @Test func applyTreatsAbsoluteAndTildeExeAsSame() throws {
        let home = try WineLauncherTests.makeHome()
        let abs = home.paths.userHome.appendingPathComponent("games/G/Game.exe").path
        // 예전 버전이 절대 경로로 저장한 games.json
        try JSONFile.write([GameProfile(id: "g", bottle: "jp", exe: abs)], to: home.paths.gamesFile)
        let setup = SetupFile(bottles: [.init(name: "jp", locale: "ja_JP.UTF-8")], games: [.init(id: "g", bottle: "jp", exe: "~/games/G/Game.exe")])
        let report = try SetupManager(paths: home.paths, runner: FakeProcessRunner()).apply(setup)
        #expect(report.updatedGames.isEmpty)
        #expect(try GameStore(paths: home.paths).get("g").exe == "~/games/G/Game.exe")
    }

    @Test func applyCreatesMissingBottle() throws {
        let home = try WineLauncherTests.makeHome()
        let fake = FakeProcessRunner()
        let system32 = home.paths.prefixDir("steam").appendingPathComponent("drive_c/windows/system32")
        fake.responder = { req in
            // wineboot --init이 prefix를 만든 것처럼 흉내 낸다
            if req.arguments == ["wineboot", "--init"] {
                try? FileManager.default.createDirectory(at: system32, withIntermediateDirectories: true)
            }
            return nil
        }
        let setup = SetupFile(bottles: [.init(name: "steam", locale: nil, dllOverrides: ["xinput1_3": "n"])])
        let report = try SetupManager(paths: home.paths, runner: fake).apply(setup)
        #expect(report.createdBottles == ["steam"])
        #expect(try BottleStore(paths: home.paths).load("steam").dllOverrides == ["xinput1_3": "n"])
        #expect(fake.requests.contains { $0.arguments.contains("--init") })
        #expect(FileOps.isDirectory(home.paths.gamesDir))
    }

    @Test func applyFailsForUnknownBottleRuntimeWithoutCreatingDirectory() throws {
        let home = try WineLauncherTests.makeHome()
        let setup = SetupFile(bottles: [.init(name: "x", runtime: "devel-1.0")])
        #expect(throws: TequilaError.self) {
            // devel-1.0은 runtimes 목록에 없어 설치되지 않으므로 보틀 생성이 실패한다
            try SetupManager(paths: home.paths, runner: FakeProcessRunner()).apply(setup)
        }
        #expect(!FileOps.exists(home.paths.bottleDir("x")))
    }
}

final class Collector: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var items: [String] = []
    func add(_ s: String) { lock.lock(); items.append(s); lock.unlock() }
}
