import Foundation
import Testing
@testable import TequilaKit

/// 보틀 jp에 Steam과 STOVE가 있는 임시 홈
enum RecipeHome {
    static let eldenExe = #"C:\Program Files (x86)\Steam\steamapps\common\ELDEN RING\Game\eldenring.exe"#
    static let ronExe = #"C:\Program Files (x86)\Steam\steamapps\common\Ready Or Not\ReadyOrNot.exe"#

    static func make() throws -> TempHome {
        let home = try KosmicKrispTests.makeHome()
        try BundledRecipes.install(into: home)
        try makeTree(VulkanShim.directory(paths: home.paths), [VulkanShim.manifestName: "{}", VulkanShim.fileName: "x"])
        try makeTree(steam(home), ["steam.exe": ""])
        return home
    }

    static func steam(_ home: TempHome, bottle: String = "jp") -> URL {
        home.paths.prefixDir(bottle).appendingPathComponent("drive_c/Program Files (x86)/Steam", isDirectory: true)
    }

    static func manifest(_ appid: Int, _ folder: String, flags: Int = 4) -> String {
        "\"AppState\"\n{\n\t\"appid\"\t\t\"\(appid)\"\n\t\"name\"\t\t\"\(folder)\"\n\t\"StateFlags\"\t\t\"\(flags)\"\n\t\"installdir\"\t\t\"\(folder)\"\n\t\"UserConfig\"\n\t{\n\t\t\"installdir\"\t\t\"nope\"\n\t}\n}\n"
    }

    static func installElden(_ home: TempHome, flags: Int = 4, exe: Bool = true, library: URL? = nil) throws {
        let root = library ?? steam(home)
        try makeTree(root, ["steamapps/appmanifest_1245620.acf": manifest(1245620, "ELDEN RING", flags: flags)])
        if exe { try makeTree(root, ["steamapps/common/ELDEN RING/Game/eldenring.exe": ""]) }
    }

    static func installRoN(_ home: TempHome) throws {
        try makeTree(steam(home), [
            "steamapps/appmanifest_1144200.acf": manifest(1144200, "Ready Or Not"),
            "steamapps/common/Ready Or Not/ReadyOrNot.exe": "",
        ])
    }

    static func games(_ home: TempHome) throws -> [GameProfile] { try GameStore(paths: home.paths).all() }
    static func state(_ home: TempHome) throws -> RecipeState { try RecipeStateStore(paths: home.paths).load() }

    /// 값을 직접 넣어 쓰던 엘든링. root는 그 값을 넣은 맥의 데이터 폴더
    static func handMade(root: String) -> GameProfile {
        GameProfile(id: "elden", title: "ELDEN RING", bottle: "jp", exe: eldenExe, env: [
            "MESA_KK_GPU_CAPTURE": "1", "SteamAppId": "1245620", "SteamGameId": "1245620", "VKD3D_CAPS_OVERRIDE": "feature_level=12.0",
            "TEQUILA_VK_DRIVER": root + "/components/kosmickrisp/20261128_1/libvulkan_kosmickrisp.dylib",
            "VK_DRIVER_FILES": root + "/components/vkshim/icd.json",
        ], dllOverrides: ["d3d10core": "b", "d3d11": "b", "dxgi": "b"])
    }
}

@Suite("설치된 레시피 게임 찾기")
struct RecipeScannerTests {
    private func found(_ home: TempHome) -> [InstalledRecipeGame] {
        RecipeScanner(paths: home.paths).installed(RecipeStore(paths: home.paths).load().recipes)
    }

    @Test func stateFlags() throws {
        for (flags, expected) in [(4, 1), (6, 1), (1026, 0), (2, 0)] {
            let home = try RecipeHome.make()
            try RecipeHome.installElden(home, flags: flags)
            #expect(found(home).count == expected, "\(flags)")
        }
    }

    @Test func exeMustExist() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home, exe: false)
        #expect(found(home).isEmpty)
    }

    @Test func exeIsAWindowsPath() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        #expect(found(home).map(\.exe) == [RecipeHome.eldenExe])
        #expect(found(home).map(\.bottle) == ["jp"])
    }

    @Test func otherLibraryFolder() throws {
        let home = try RecipeHome.make()
        let disk = home.url.appendingPathComponent("disk")
        try RecipeHome.installElden(home, library: disk.appendingPathComponent("SteamLibrary"))
        try makeTree(home.paths.prefixDir("jp"), ["dosdevices/": ""])
        try FileManager.default.createSymbolicLink(at: home.paths.prefixDir("jp").appendingPathComponent("dosdevices/e:"), withDestinationURL: disk)
        let vdf = "\"libraryfolders\"\n{\n\t\"0\"\n\t{\n\t\t\"path\"\t\t\"C:\\\\Program Files (x86)\\\\Steam\"\n\t}\n\t\"1\"\n\t{\n\t\t\"path\"\t\t\"E:\\\\SteamLibrary\"\n\t}\n}\n"
        try makeTree(RecipeHome.steam(home), ["steamapps/libraryfolders.vdf": vdf])
        #expect(RecipeScanner.libraryPaths(vdf: vdf) == [#"C:\Program Files (x86)\Steam"#, #"E:\SteamLibrary"#])
        #expect(found(home).map(\.exe) == [#"E:\SteamLibrary\steamapps\common\ELDEN RING\Game\eldenring.exe"#])
    }

    @Test func stoveGameNeedsStove() throws {
        let home = try RecipeHome.make()
        try makeTree(home.paths.prefixDir("jp"), ["drive_c/ProgramData/Smilegate/Games/ChaosZeroNightmare/bin/ssr-stove-shield.exe": ""])
        #expect(found(home).isEmpty)
        try makeTree(home.paths.prefixDir("jp"), ["drive_c/ProgramData/Smilegate/STOVE/STOVE.exe": ""])
        #expect(found(home).map(\.recipe.id) == ["chaos-zero-nightmare"])
    }
}

@Suite("레시피 게임 등록하고 맞추기")
struct RecipeSyncTests {
    @discardableResult
    private func run(_ home: TempHome, macOS: Int = 27) throws -> RecipeSync.Result {
        try RecipeSync(paths: home.paths, macOSMajor: macOS).run()
    }

    @Test func newGameIsRegistered() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        let result = try run(home)
        #expect(result.added.map(\.id) == ["eldenring"])
        let game = try #require(RecipeHome.games(home).first)
        #expect(game.title == "ELDEN RING" && game.bottle == "jp" && game.exe == RecipeHome.eldenExe)
        #expect(game.env.isEmpty && game.dllOverrides.isEmpty)
        #expect(try RecipeHome.state(home).games == ["eldenring": .init(recipe: "eldenring", enabled: true, launch: .exe)])
    }

    @Test func takenIDGetsANumber() throws {
        let home = try RecipeHome.make()
        try GameStore(paths: home.paths).add(GameProfile(id: "eldenring", bottle: "jp", exe: #"C:\other.exe"#))
        try RecipeHome.installElden(home)
        #expect(try run(home).added.map(\.id) == ["eldenring-2"])
    }

    @Test func newReadyOrNotUsesSteam() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installRoN(home)
        try run(home)
        #expect(try RecipeHome.state(home).games["ready-or-not"]?.launch == .steam(1144200))
    }

    @Test func registeredGameKeepsItsLaunchMethod() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installRoN(home)
        // 대소문자가 다르고 맥 경로로 등록돼 있어도 같은 게임이다
        let mac = RecipeHome.steam(home).path + "/steamapps/common/ready or not/readyornot.exe"
        try GameStore(paths: home.paths).add(GameProfile(id: "ron", bottle: "jp", exe: mac))
        let result = try run(home)
        #expect(result.added.isEmpty && result.linked == ["ron"])
        #expect(try RecipeHome.state(home).games == ["ron": .init(recipe: "ready-or-not", enabled: true, launch: .exe)])
    }

    @Test func equalValuesMoveToTheRecipe() throws {
        for root in ["home", "/Users/someone/Library/Application Support/tequila"] {
            let home = try RecipeHome.make()
            try RecipeHome.installElden(home)
            let before = RecipeHome.handMade(root: root == "home" ? home.paths.home.path : root)
            try GameStore(paths: home.paths).add(before)
            let original = try Data(contentsOf: home.paths.gamesFile)
            #expect(try run(home).linked == ["elden"])
            let game = try #require(RecipeHome.games(home).first)
            #expect(game.env.isEmpty && game.dllOverrides.isEmpty, "\(root)")
            #expect(try Data(contentsOf: home.paths.gamesBackupFile) == original)
            let layer = try #require(try RecipeLayer.active(for: game, paths: home.paths))
            #expect(layer.env["VK_DRIVER_FILES"] == home.paths.home.path + "/components/vkshim/icd.json")
        }
    }

    @Test func differentValuesAreLeftAloneUntilAsked() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        var game = RecipeHome.handMade(root: home.paths.home.path)
        game.env["VKD3D_CAPS_OVERRIDE"] = "mine"
        game.env["DXVK_HUD"] = "fps"
        try GameStore(paths: home.paths).add(game)
        let sync = RecipeSync(paths: home.paths, macOSMajor: 27)
        #expect(try sync.run() == RecipeSync.Result())
        #expect(try RecipeHome.games(home) == [game])
        #expect(sync.offer(for: game)?.id == "eldenring")

        try sync.enable("elden")
        #expect(try RecipeHome.games(home).first?.env == ["VKD3D_CAPS_OVERRIDE": "mine", "DXVK_HUD": "fps"])
        #expect(try RecipeHome.games(home).first?.dllOverrides == [:])
        #expect(sync.offer(for: game) == nil)
        #expect(try RecipeHome.state(home).games["elden"] == .init(recipe: "eldenring", enabled: true, launch: .exe))
    }

    @Test func pathOutsideADataFolderIsDifferent() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        try GameStore(paths: home.paths).add(RecipeHome.handMade(root: "/Users/someone/mydriver"))
        #expect(try run(home).linked.isEmpty)
    }

    @Test func runningTwiceChangesNothing() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        try RecipeHome.installRoN(home)
        try run(home)
        let games = try Data(contentsOf: home.paths.gamesFile), state = try Data(contentsOf: home.paths.recipeStateFile)
        #expect(try run(home) == RecipeSync.Result())
        #expect(try Data(contentsOf: home.paths.gamesFile) == games)
        #expect(try Data(contentsOf: home.paths.recipeStateFile) == state)
    }

    /// 앱은 30초마다 뒤에서 이것만 보고, 할 일이 있을 때만 파일을 고친다
    @Test func hasWorkOnlyLooks() throws {
        let home = try RecipeHome.make()
        let sync = RecipeSync(paths: home.paths, macOSMajor: 27)
        #expect(try !sync.hasWork())
        try RecipeHome.installElden(home)
        #expect(try sync.hasWork())
        #expect(try RecipeHome.games(home).isEmpty && RecipeHome.state(home) == RecipeState())
        try sync.run()
        #expect(try !sync.hasWork())
        var mine = RecipeHome.handMade(root: "/x")
        mine.env = ["OTHER": "1"]
        try GameStore(paths: home.paths).save([mine])
        try RecipeStateStore(paths: home.paths).update { $0 = RecipeState() }
        #expect(try !sync.hasWork() && sync.offer(for: mine)?.id == "eldenring")
    }

    @Test func turnedOffStaysOff() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installRoN(home)
        try run(home)
        let sync = RecipeSync(paths: home.paths, macOSMajor: 27)
        try sync.disable("ready-or-not")
        try sync.run()
        #expect(try RecipeHome.state(home).games["ready-or-not"] == .init(recipe: "ready-or-not", enabled: false, launch: .steam(1144200)))
        try sync.enable("ready-or-not")
        #expect(try RecipeHome.state(home).games["ready-or-not"]?.launch == .steam(1144200))
    }

    @Test func removedGameStaysAway() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        try run(home)
        let store = GameStore(paths: home.paths)
        try store.remove(["eldenring"])
        #expect(try RecipeHome.state(home).games.isEmpty)
        #expect(try run(home).added.isEmpty)
        // 지웠다 다시 받아도 마찬가지
        #expect(try RecipeHome.games(home).isEmpty)

        try store.add(GameProfile(id: "again", bottle: "jp", exe: RecipeHome.eldenExe))
        #expect(try RecipeHome.state(home).dismissed.isEmpty)
        #expect(try run(home).linked == ["again"])
    }

    @Test func uninstalledGameKeepsItsSettings() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        try run(home)
        let game = try #require(RecipeHome.games(home).first)
        #expect(RecipeScanner.isInstalled(game, paths: home.paths))
        try FileManager.default.removeItem(at: RecipeHome.steam(home).appendingPathComponent("steamapps"))
        try run(home)
        #expect(!RecipeScanner.isInstalled(game, paths: home.paths))
        #expect(try RecipeHome.games(home) == [game])
        try RecipeHome.installElden(home)
        #expect(try run(home) == RecipeSync.Result())
    }

    @Test func steamCMDCopyIsLinkedButNeverAdded() throws {
        let home = try RecipeHome.make()
        let dir = home.paths.gamesDir.appendingPathComponent("steam/Ready or Not")
        try makeTree(dir, ["ReadyOrNot.exe": "", "steamapps/appmanifest_1144200.acf": RecipeHome.manifest(1144200, "Ready or Not")])
        #expect(try run(home) == RecipeSync.Result())
        try GameStore(paths: home.paths).add(GameProfile(id: "ron", bottle: "jp", exe: dir.appendingPathComponent("ReadyOrNot.exe").path))
        #expect(try run(home).linked == ["ron"])
        #expect(try RecipeHome.state(home).games["ron"]?.launch == .exe)
    }

    @Test func olderMacOSDoesNothing() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        let game = RecipeHome.handMade(root: home.paths.home.path)
        #expect(try run(home, macOS: 25) == RecipeSync.Result())
        try GameStore(paths: home.paths).add(game)
        #expect(try run(home, macOS: 25) == RecipeSync.Result())
        #expect(try RecipeHome.games(home) == [game])
        #expect(!FileOps.exists(home.paths.recipeStateFile))
    }

    @Test func brokenFilesAreNotOverwritten() throws {
        for keyPath in [\Paths.gamesFile, \Paths.recipeStateFile] {
            let home = try RecipeHome.make()
            try RecipeHome.installElden(home)
            try Data("{".utf8).write(to: home.paths[keyPath: keyPath])
            #expect(throws: (any Error).self) { try run(home) }
            #expect(try Data(contentsOf: home.paths[keyPath: keyPath]) == Data("{".utf8))
            let other = keyPath == \Paths.gamesFile ? home.paths.recipeStateFile : home.paths.gamesFile
            #expect(!FileOps.exists(other))
        }
    }

    @Test func deletingTheBottleForgetsRemovedGames() throws {
        let home = try RecipeHome.make()
        try RecipeStateStore(paths: home.paths).update {
            $0.dismissed = [.init(recipe: "eldenring", bottle: "jp"), .init(recipe: "eldenring", bottle: "other")]
        }
        try GameStore(paths: home.paths).add(GameProfile(id: "elden", bottle: "jp", exe: RecipeHome.eldenExe))
        try RecipeStateStore(paths: home.paths).update { $0.games["elden"] = .init(recipe: "eldenring", enabled: true, launch: .exe) }
        _ = try BottleManager(paths: home.paths, runner: FakeProcessRunner()).delete("jp")
        // 앱은 보틀을 지운 다음 게임 등록을 해제한다
        try GameStore(paths: home.paths).remove(["elden"])
        #expect(try RecipeHome.state(home).dismissed == [.init(recipe: "eldenring", bottle: "other")])
    }

    /// 레시피를 모르는 옛 버전이 games.json을 다시 써도 켜짐·꺼짐이 남는다
    @Test func oldBuildRewritingGamesKeepsState() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        try run(home)
        try RecipeSync(paths: home.paths, macOSMajor: 27).disable("eldenring")
        try GameStore(paths: home.paths).save(try RecipeHome.games(home))
        #expect(try RecipeHome.state(home).games["eldenring"]?.enabled == false)
    }

    // MARK: 다른 맥으로 옮기기

    @Test func setupFileCarriesTheChoiceNotTheValues() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        try GameStore(paths: home.paths).add(RecipeHome.handMade(root: home.paths.home.path))
        try run(home)
        let setup = try SetupManager(paths: home.paths, runner: FakeProcessRunner()).snapshot()
        let text = String(decoding: try JSONFile.makeEncoder().encode(setup), as: UTF8.self)
        #expect(!text.contains(home.paths.home.path) && !text.contains("VKD3D_CAPS_OVERRIDE"))

        let other = try RecipeHome.make()
        let copy = try JSONFile.makeDecoder().decode(SetupFile.self, from: Data(text.utf8))
        try SetupManager(paths: other.paths, runner: FakeProcessRunner()).apply(copy)
        let game = try #require(try GameStore(paths: other.paths).all().first { $0.id == "elden" })
        let layer = try #require(try RecipeLayer.active(for: game, paths: other.paths))
        #expect(layer.env["VK_DRIVER_FILES"] == other.paths.home.path + "/components/vkshim/icd.json")
    }

    @Test func gamesWithoutRecipesExportAsBefore() throws {
        let home = try RecipeHome.make()
        try GameStore(paths: home.paths).add(GameProfile(id: "x", bottle: "jp", exe: #"C:\x.exe"#))
        let setup = try SetupManager(paths: home.paths, runner: FakeProcessRunner()).snapshot()
        #expect(!String(decoding: try JSONFile.makeEncoder().encode(setup), as: UTF8.self).contains("recipe"))
    }

    /// 남의 홈 폴더 경로가 든 옛 설정 파일을 적용해도 그 경로가 레시피를 덮지 않는다
    /// 남의 맥의 다른 드라이버 판 경로도 여기에는 없는 파일이다. 레시피를 덮으면 드라이버를 못 찾는다
    @Test func foreignPathOfAnotherDriverVersion() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        var game = RecipeHome.handMade(root: "/Users/someone/Library/Application Support/tequila")
        let old = try #require(game.env[VulkanShim.driverVariable])
        game.env[VulkanShim.driverVariable] = old.replacingOccurrences(of: "20261128_1", with: "20261101")
        try #require(game.env[VulkanShim.driverVariable] != old)
        try GameStore(paths: home.paths).add(game)
        try run(home)
        #expect(try RecipeHome.games(home).first?.env == [:])
    }

    /// 이 맥에 있는 다른 판을 직접 고른 것은 사용자의 값이다
    @Test func installedDriverVersionChosenByHandStays() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        var game = RecipeHome.handMade(root: home.paths.home.path)
        let mine = home.paths.componentsDir.appendingPathComponent("kosmickrisp/20261101/libvulkan_kosmickrisp.dylib")
        try makeTree(home.paths.componentsDir, ["kosmickrisp/20261101/libvulkan_kosmickrisp.dylib": ""])
        game.env[VulkanShim.driverVariable] = mine.path
        try GameStore(paths: home.paths).add(game)
        try run(home)
        #expect(try RecipeHome.games(home).first?.env[VulkanShim.driverVariable] == mine.path)
    }

    @Test(arguments: [true, false]) func oldSetupWithForeignPaths(alreadyLinked: Bool) throws {
        let source = try RecipeHome.make()
        try GameStore(paths: source.paths).add(RecipeHome.handMade(root: "/Users/someone/Library/Application Support/tequila"))
        let setup = try SetupManager(paths: source.paths, runner: FakeProcessRunner()).snapshot()

        let home = try RecipeHome.make()
        try RecipeHome.installElden(home)
        if alreadyLinked {
            try GameStore(paths: home.paths).add(GameProfile(id: "elden", bottle: "jp", exe: RecipeHome.eldenExe))
            try run(home)
        }
        try SetupManager(paths: home.paths, runner: FakeProcessRunner()).apply(setup)
        try run(home)
        #expect(try RecipeHome.games(home).first?.env == [:])
        #expect(try RecipeHome.state(home).games["elden"]?.enabled == true)
    }
}
