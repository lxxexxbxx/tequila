import Foundation
import Testing
@testable import TequilaKit

@Suite("steamcmd")
struct SteamTests {
    static func acf(appid: Int, name: String, flags: Int) -> String {
        """
        "AppState"
        {
        \t"appid"\t\t"\(appid)"
        \t"name"\t\t"\(name)"
        \t"StateFlags"\t\t"\(flags)"
        \t"installdir"\t\t"\(name)"
        \t"buildid"\t\t"20000001"
        \t"UserConfig"
        \t{
        \t\t"name"\t\t"nested"
        \t}
        }
        """
    }

    @Test func argumentsPutPlatformAndDirBeforeLogin() {
        let args = SteamCMD.appUpdateArguments(appid: 1234560, installDir: URL(fileURLWithPath: "/g/steam/X"), account: "me", validate: false)
        #expect(args == ["+@sSteamCmdForcePlatformType", "windows", "+force_install_dir", "/g/steam/X", "+login", "me", "+app_update", "1234560", "+quit"])
        #expect(SteamCMD.appUpdateArguments(appid: 1, installDir: URL(fileURLWithPath: "/x"), account: "me", validate: true).suffix(3) == ["1", "validate", "+quit"])
        #expect(SteamCMD.loginArguments(account: "me") == ["+login", "me", "+quit"])
    }

    @Test func accountNameRejectsCommands() throws {
        try SteamCMD.validateAccount("my_account01")
        for bad in ["", "+quit", "a b", "계정", "me;rm"] {
            #expect(throws: TequilaError.self) { try SteamCMD.validateAccount(bad) }
        }
    }

    @Test func parsesManifestTopLevelOnly() {
        let m = SteamCMD.parseManifest(Self.acf(appid: 1234560, name: "Sample-Game", flags: 4), appid: 1234560)
        #expect(m == SteamCMD.AppManifest(appid: 1234560, name: "Sample-Game", stateFlags: 4, buildID: "20000001", installDir: "Sample-Game"))
        #expect(m?.isFullyInstalled == true)
        #expect(SteamCMD.parseManifest(Self.acf(appid: 1, name: "X", flags: 6), appid: 1)?.isFullyInstalled == false)
        #expect(SteamCMD.parseManifest(Self.acf(appid: 1, name: "X", flags: 4), appid: 2) == nil)
        #expect(SteamCMD.parseManifest("garbage", appid: 1) == nil)
    }

    @Test func parsesStoreInfo() {
        let json = #"{"1234560":{"success":true,"data":{"name":"Sample-Game","platforms":{"windows":true,"mac":false}}}}"#
        #expect(SteamCMD.parseStoreInfo(Data(json.utf8), appid: 1234560) == .init(name: "Sample-Game", windows: true))
        #expect(SteamCMD.parseStoreInfo(Data(#"{"5":{"success":false}}"#.utf8), appid: 5) == nil)
        #expect(SteamCMD.parseStoreInfo(Data(json.utf8), appid: 1) == nil)
    }

    @Test func folderNames() {
        #expect(SteamCMD.folderName("Sample-Game", appid: 1) == "Sample-Game")
        #expect(SteamCMD.folderName("Half: Life / 2?", appid: 1) == "Half_ Life _ 2_")
        #expect(SteamCMD.folderName("  ..hidden ", appid: 1) == "hidden")
        #expect(SteamCMD.folderName("", appid: 42) == "app-42")
    }

    @Test func findsPreviouslyDownloadedFolder() throws {
        let home = try TempHome()
        let steam = SteamCMD(paths: home.paths, runner: FakeProcessRunner())
        let renamed = steam.libraryDir.appendingPathComponent("My Copy")
        try makeTree(renamed, ["steamapps/appmanifest_10.acf": Self.acf(appid: 10, name: "Ten", flags: 4)])
        try makeTree(steam.libraryDir.appendingPathComponent("Other"), ["steamapps/appmanifest_20.acf": Self.acf(appid: 20, name: "Twenty", flags: 4)])
        #expect(steam.installedDirectory(appid: 10)?.lastPathComponent == "My Copy")
        #expect(steam.installedDirectory(appid: 30) == nil)
        #expect(SteamCMD.manifest(in: renamed, appid: 10)?.name == "Ten")
    }

    @Test func registersUnityGameOnceAndReportsAmbiguity() throws {
        let home = try TempHome()
        let steam = SteamCMD(paths: home.paths, runner: FakeProcessRunner())
        let dir = steam.libraryDir.appendingPathComponent("Sample-Game")
        try makeTree(dir, [
            "Sample-Game.exe": "", "Sample-Game_Data/": "", "UnityCrashHandler64.exe": "",
            "steamapps/appmanifest_1234560.acf": Self.acf(appid: 1234560, name: "Sample-Game", flags: 4),
        ])
        guard case .added(let game) = try steam.register(dir: dir, title: "Sample-Game", bottle: "steam", id: nil, appid: 1234560) else {
            Issue.record("등록되지 않음"); return
        }
        #expect(game.id == "sample-game")
        #expect(game.exe == "~/games/steam/Sample-Game/Sample-Game.exe")
        #expect(game.launcher == .wine)
        // 다시 받으면(업데이트) 새로 등록하지 않는다
        #expect(try steam.register(dir: dir, title: "Sample-Game", bottle: "steam", id: nil, appid: 1234560) == .existing(game))

        // steamcmd가 폴더를 소문자로 만든 경우에도 같은 게임으로 본다
        #expect(try steam.register(dir: steam.libraryDir.appendingPathComponent("sample-game"), title: "Sample-Game", bottle: "steam", id: nil, appid: 1234560) == .existing(game))

        let two = steam.libraryDir.appendingPathComponent("Two")
        try makeTree(two, ["Alpha.exe": "", "Beta.exe": ""])
        #expect(try steam.register(dir: two, title: "Two", bottle: "steam", id: nil, appid: 2) == .ambiguous(["Alpha.exe", "Beta.exe"]))
        let none = steam.libraryDir.appendingPathComponent("None")
        try makeTree(none, ["readme.txt": ""])
        #expect(try steam.register(dir: none, title: "None", bottle: "steam", id: nil, appid: 3) == .noExecutable)
    }

    @Test func installExtractsArchive() throws {
        let home = try TempHome()
        let runner = LiveProcessRunner(scratchDirectory: home.paths.tmpDir)
        let src = home.url.appendingPathComponent("src")
        try makeTree(src, ["steamcmd.sh": "#!/bin/sh\n", "steamcmd": "bin", "Frameworks/x.dylib": ""])
        let archive = home.url.appendingPathComponent("steamcmd_osx.tar.gz")
        #expect(try runner.run(ProcessRequest(executable: "/usr/bin/tar", arguments: ["-czf", archive.path, "-C", src.path, "."])).succeeded)
        let steam = SteamCMD(paths: home.paths, runner: runner, fetch: { _ in Data() }, download: { _, dest in
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: archive, to: dest)
        })
        #expect(!steam.isInstalled)
        try steam.install()
        #expect(steam.isInstalled)
        #expect(FileOps.exists(home.paths.steamcmdDir.appendingPathComponent("Frameworks/x.dylib")))
        #expect(!FileOps.exists(home.paths.downloadsDir.appendingPathComponent("steamcmd_osx.tar.gz")))
        try steam.install() // 이미 있으면 그대로
    }

    @Test func settingsKeepSteamAccount() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"defaultRuntime":null,"autoExport":true}"#.utf8))
        #expect(old.steamAccount == nil)
        #expect(!String(decoding: try JSONEncoder().encode(old), as: UTF8.self).contains("steamAccount"))
        let s = Settings(steamAccount: "me")
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s)).steamAccount == "me")
    }

    @Test func restoresFolderCaseAfterSteamcmdLowercases() throws {
        let home = try TempHome()
        let lib = home.url.appendingPathComponent("lib")
        try makeTree(lib, ["sample-game/Sample-Game.exe": ""])
        let wanted = lib.appendingPathComponent("Sample-Game", isDirectory: true)
        let result = SteamCMD.restoreFolderCase(wanted)
        #expect(result == wanted)
        #expect(try FileManager.default.contentsOfDirectory(atPath: lib.path) == ["Sample-Game"])
        #expect(FileOps.exists(wanted.appendingPathComponent("Sample-Game.exe")))
        #expect(SteamCMD.restoreFolderCase(wanted) == wanted) // 이미 맞으면 그대로
    }
}
