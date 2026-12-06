import Foundation
import Testing
@testable import TequilaKit

@Suite("맥용 NW.js")
struct NWJSTests {
    static let mvManifest = #"{"name":"","main":"www/index.html","js-flags":"--expose-gc","window":{"title":"","width":816}}"#

    @Test func detectsNWJSGameFolder() throws {
        let home = try TempHome()
        let mv = home.url.appendingPathComponent("MV")
        try makeTree(mv, ["Game.exe": "", "nw.dll": "", "package.json": Self.mvManifest, "www/index.html": ""])
        try makeTree(home.url.appendingPathComponent("Unity"), ["Game.exe": "", "Game_Data/": ""])
        #expect(NWJSApp.appDirectory(forExe: mv.appendingPathComponent("Game.exe").path)?.lastPathComponent == "MV")
        #expect(NWJSApp.appDirectory(forExe: home.url.appendingPathComponent("Unity/Game.exe").path) == nil)
        #expect(NWJSApp.appDirectory(forExe: "C:\\\\Games\\\\Game.exe") == nil)
    }

    @Test func namedPackageRunsInPlace() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("Named")
        try makeTree(dir, ["nw.dll": "", "package.json": #"{"name":"rmmv","main":"www/index.html"}"#])
        #expect(try NWJSApp.runDirectory(appDir: dir, id: "named", workDir: home.url.appendingPathComponent("work")) == dir)
    }

    /// name이 비면 새 NW.js가 거부한다 → 래퍼에 name을 채우고 게임 파일은 링크
    @Test func emptyNameGetsWrapperAndSavesStayInGameFolder() throws {
        let home = try TempHome()
        let mv = home.url.appendingPathComponent("MV")
        try makeTree(mv, ["nw.dll": "", "package.json": Self.mvManifest, "www/index.html": "", "www/save/file1.rpgsave": "s"])
        let work = home.url.appendingPathComponent("work")
        let run = try NWJSApp.runDirectory(appDir: mv, id: "rj01000001", workDir: work)
        #expect(run == work.appendingPathComponent("app", isDirectory: true))
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: run.appendingPathComponent("package.json"))) as? [String: Any]
        #expect(manifest?["name"] as? String == "rj01000001")
        #expect(manifest?["js-flags"] as? String == "--expose-gc")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: run.appendingPathComponent("www").path) == mv.appendingPathComponent("www").path)
        // 세이브를 래퍼 쪽 경로로 써도 실제 게임 폴더에 들어간다
        try Data("new".utf8).write(to: run.appendingPathComponent("www/save/file2.rpgsave"))
        #expect(FileOps.exists(mv.appendingPathComponent("www/save/file2.rpgsave")))
        // MV는 www 안에 저장하므로 게임 폴더 최상위에 save/를 만들지 않는다
        #expect(!FileOps.exists(mv.appendingPathComponent("save")))
        // 다시 만들어도 된다
        _ = try NWJSApp.runDirectory(appDir: mv, id: "rj01000001", workDir: work)
        #expect(FileOps.exists(mv.appendingPathComponent("www/save/file1.rpgsave")))
    }

    @Test func mzRootMainGetsRealSaveFolder() throws {
        let home = try TempHome()
        let mz = home.url.appendingPathComponent("MZ")
        try makeTree(mz, ["nw.dll": "", "package.json": #"{"name":"","main":"index.html"}"#, "index.html": "", "js/rmmz_core.js": ""])
        let run = try NWJSApp.runDirectory(appDir: mz, id: "mz", workDir: home.url.appendingPathComponent("work"))
        #expect(FileOps.isDirectory(mz.appendingPathComponent("save")))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: run.appendingPathComponent("save").path) == mz.appendingPathComponent("save").path)
    }

    @Test func checksumAndVersionOrder() {
        let sums = "abc123  nwjs-v0.121.0-osx-arm64.zip\nDEF456  nwjs-v0.121.0-osx-x64.zip\n"
        #expect(NWJSManager.checksum(for: "nwjs-v0.121.0-osx-x64.zip", in: sums) == "def456")
        #expect(NWJSManager.checksum(for: "nope.zip", in: sums) == nil)
        #expect(NWJSManager.compare("0.121.0", "0.99.1") == .orderedDescending)
        #expect(NWJSManager.compare("0.29.0", "0.29") == .orderedSame)
    }

    @Test func installVerifiesChecksumAndExtracts() throws {
        let home = try TempHome()
        let runner = LiveProcessRunner(scratchDirectory: home.paths.tmpDir)
        // 가짜 nwjs.app을 담은 zip
        let src = home.url.appendingPathComponent("src/nwjs-v9.9.9-osx-\(NWJSManager.architecture)")
        try makeTree(src, ["nwjs.app/Contents/MacOS/nwjs": "bin", "credits.html": ""])
        let zip = home.url.appendingPathComponent(NWJSManager.archiveName("9.9.9"))
        #expect(try runner.run(ProcessRequest(executable: "/usr/bin/ditto", arguments: ["-c", "-k", "--keepParent", src.path, zip.path])).succeeded)
        let hash = try FileOps.sha256(of: zip)

        func manager(_ sums: String) -> NWJSManager {
            NWJSManager(paths: home.paths, runner: runner, fetch: { url in
                url.lastPathComponent == "versions.json" ? Data(#"{"stable":"v9.9.9"}"#.utf8) : Data(sums.utf8)
            }, download: { _, dest in
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: zip, to: dest)
            })
        }
        #expect(throws: TequilaError.self) {
            try manager("0000  \(NWJSManager.archiveName("9.9.9"))").install(version: nil)
        }
        #expect(manager("").installedVersions().isEmpty)

        let good = manager("\(hash)  \(NWJSManager.archiveName("9.9.9"))")
        #expect(try good.install(version: nil) == "9.9.9")
        #expect(good.installedVersions() == ["9.9.9"])
        #expect(good.executable()?.path == home.paths.nwjsDir("9.9.9").appendingPathComponent("nwjs.app/Contents/MacOS/nwjs").path)
        #expect(!FileOps.exists(home.paths.downloadsDir.appendingPathComponent(NWJSManager.archiveName("9.9.9"))))
    }

    @Test func profileDefaultsToWineAndKeepsLauncher() throws {
        let old = #"{"id":"a","bottle":"jp","exe":"~/games/a/Game.exe"}"#
        #expect(try JSONDecoder().decode(GameProfile.self, from: Data(old.utf8)).launcher == .wine)
        let p = GameProfile(id: "b", bottle: "jp", exe: "/x/Game.exe", launcher: .nwjs)
        #expect(try JSONDecoder().decode(GameProfile.self, from: JSONEncoder().encode(p)).launcher == .nwjs)
        let g = SetupFile.GameSetup(id: "b", bottle: "jp", exe: "~/x", launcher: .nwjs)
        #expect(try JSONDecoder().decode(SetupFile.GameSetup.self, from: JSONEncoder().encode(g)).launcher == .nwjs)
        let w = String(decoding: try JSONEncoder().encode(SetupFile.GameSetup(id: "c", bottle: "jp", exe: "~/y")), as: UTF8.self)
        #expect(!w.contains("launcher"))
    }

    @Test func importRegistersMVGameWithNWJS() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try makeTree(package, [:])
        try JSONFile.write(TransferManifest(games: [.init(name: "예시 게임 둘", engine: "rpgmaker-mv")]), to: package.appendingPathComponent("manifest.json"))
        try makeTree(home.paths.gamesDir.appendingPathComponent("RJ01000001/예시 게임 둘"), [
            "Game.exe": "", "nw.dll": "", "package.json": Self.mvManifest, "www/index.html": "",
        ])
        let game = try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(package: package, options: .init(bottle: "jp")).games[0]
        #expect(game.launcher == .nwjs)
        #expect(try GameStore(paths: home.paths).get("rj01000001").launcher == .nwjs)
    }
}
