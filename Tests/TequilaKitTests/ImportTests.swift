import Foundation
import Testing
@testable import TequilaKit

/// 테스트용 파일 트리 만들기
func makeTree(_ root: URL, _ files: [String: String]) throws {
    for (path, content) in files {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if path.hasSuffix("/") {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } else {
            try Data(content.utf8).write(to: url)
        }
    }
}

@Suite("게임 id 만들기")
struct IdentifierSuggestTests {
    @Test func suggests() {
        #expect(Identifier.suggest(from: "Sampler's bad day") == "sampler-s-bad-day")
        #expect(Identifier.suggest(from: "RJ01234567") == "rj01234567")
        #expect(Identifier.suggest(from: "  --Foo__Bar!! 2  ") == "foo-bar-2")
        #expect(Identifier.suggest(from: "シャハタの悪い日") == nil)
        #expect(Identifier.suggest(from: String(repeating: "abc ", count: 20))?.count ?? 0 <= 32)
    }

    @Test func uniqueFallsBackAndAddsSuffix() {
        #expect(Identifier.unique(from: ["ゲーム", "RJ01"], taken: []) == "rj01")
        #expect(Identifier.unique(from: ["ゲーム"], taken: []) == "game")
        #expect(Identifier.unique(from: ["foo"], taken: ["foo", "foo-2"]) == "foo-3")
    }
}

@Suite("전송 폴더 manifest")
struct TransferManifestTests {
    @Test func loadsWithBOMAndDefaults() throws {
        let home = try TempHome()
        let json = #"{"format":"tequila-transfer","version":1,"games":[{"name":"G","folder":"games/G","saves":[{"profilePath":"AppData/LocalLow/Co/G","package":"saves/G/AppData/LocalLow/Co/G"}]}]}"#
        try (Data([0xEF, 0xBB, 0xBF]) + Data(json.utf8)).write(to: home.url.appendingPathComponent("manifest.json"))
        let m = try TransferManifest.load(from: home.url)
        #expect(m.games.count == 1)
        #expect(m.games[0].registry.isEmpty)
        #expect(m.games[0].displayTitle == "G")
        #expect(m.extraSaves.isEmpty)
    }

    @Test func rejectsPathsOutside() {
        func check(_ game: TransferManifest.Game) -> Bool {
            (try? TransferManifest(games: [game]).validate()) != nil
        }
        #expect(check(.init(name: "G", folder: "games/G")))
        #expect(!check(.init(name: "../G")))
        #expect(!check(.init(name: "a/b")))
        #expect(!check(.init(name: "G", folder: "/etc")))
        #expect(!check(.init(name: "G", folder: "games/../../x")))
        #expect(!check(.init(name: "G", saves: [.init(profilePath: "Desktop/x", package: "saves/G/Desktop/x")])))
        #expect(!check(.init(name: "G", saves: [.init(profilePath: "AppData/../../x", package: "saves/G/x")])))
        #expect(check(.init(name: "G", saves: [.init(profilePath: "Saved Games/G", package: "saves/G/Saved Games/G")])))
    }

    @Test func notAPackage() throws {
        let home = try TempHome()
        #expect(throws: TequilaError.self) { try TransferManifest.load(from: home.url) }
    }
}

@Suite("실행 파일 고르기")
struct ExeFinderTests {
    @Test func unityPrefersExeWithDataFolder() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("Sampler")
        try makeTree(dir, [
            "Windows/Sampler's bad day/Sampler's bad day.exe": "", "Windows/Sampler's bad day/Sampler's bad day_Data/": "",
            "Windows/Sampler's bad day/UnityCrashHandler64.exe": "", "Windows/Sampler's bad day/unins000.exe": "",
        ])
        let c = ExeFinder.candidates(in: dir)
        #expect(c.map(\.relativePath) == ["Windows/Sampler's bad day/Sampler's bad day.exe"])
        #expect(!ExeFinder.isAmbiguous(c))
    }

    @Test func rpgMakerGameExeBeatsConfigTool() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("RJ01234567")
        try makeTree(dir, ["Game.exe": "", "Config.exe": "", "_CommonRedist/vcredist_x64.exe": "", "Redist/setup.exe": ""])
        let c = ExeFinder.candidates(in: dir)
        #expect(c.map(\.relativePath) == ["Game.exe", "Config.exe"])
        #expect(!ExeFinder.isAmbiguous(c))
    }

    @Test func unrealRootLauncherWins() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("MyProj")
        try makeTree(dir, [
            "MyProj.exe": "", "MyProj/Binaries/Win64/MyProj-Win64-Shipping.exe": "",
            "Engine/Binaries/Win64/CrashReportClient.exe": "", "Engine/Extras/Redist/UEPrereqSetup_x64.exe": "",
        ])
        #expect(ExeFinder.candidates(in: dir).first?.relativePath == "MyProj.exe")
    }

    @Test func similarExesAreAmbiguous() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("Pack")
        try makeTree(dir, ["Alpha.exe": "", "Beta.exe": ""])
        #expect(ExeFinder.isAmbiguous(ExeFinder.candidates(in: dir)))
    }
}

@Suite("이름이 바뀐 파일 찾기")
struct LenientPathTests {
    @Test func findsDriveMangledAndNormalizedNames() throws {
        let home = try TempHome()
        let nfd = "예시".decomposedStringWithCanonicalMapping
        try makeTree(home.url, ["saves/Sampler_s bad day/a.txt": "", "\(nfd) 게임/b.txt": "", "x/Foo Bar/": "", "y/Foo_Bar/": "", "y/foo-bar/": ""])
        #expect(LenientPath.resolve(home.url, "saves/Sampler's bad day/a.txt")?.lastPathComponent == "a.txt")
        #expect(LenientPath.resolve(home.url, "예시 게임/b.txt") != nil)
        #expect(LenientPath.resolve(home.url, "x/foo_bar") != nil)
        // 후보가 둘이면 고르지 않는다
        #expect(LenientPath.resolve(home.url, "y/FOO BAR") == nil)
        #expect(LenientPath.resolve(home.url, "saves/없음") == nil)
    }
}

@Suite("병합 복사")
struct MergeCopyTests {
    @Test func skipsExistingAndReplacesOlderWhenAsked() throws {
        let home = try TempHome()
        let src = home.url.appendingPathComponent("src"), dst = home.url.appendingPathComponent("dst")
        try makeTree(src, ["a.txt": "new-a", "sub/b.txt": "new-b", "sub/c.txt": "c"])
        try makeTree(dst, ["a.txt": "old-a", "sub/b.txt": "keep-b"])
        // dst의 a.txt는 오래된 파일, b.txt는 더 새로운 파일
        let fm = FileManager.default
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: dst.appendingPathComponent("a.txt").path)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 3600)], ofItemAtPath: dst.appendingPathComponent("sub/b.txt").path)

        let first = try FileOps.mergeCopy(from: src, into: dst)
        #expect(first.copied == 1 && first.skipped == 2 && first.replaced == 0)
        #expect(try String(contentsOf: dst.appendingPathComponent("a.txt"), encoding: .utf8) == "old-a")

        let trashed = Collector()
        let second = try FileOps.mergeCopy(from: src, into: dst, replaceOlder: true) { url in
            trashed.add(url.lastPathComponent)
            try fm.removeItem(at: url)
        }
        #expect(second.replaced == 1 && second.skipped == 2)
        #expect(trashed.items == ["a.txt"])
        #expect(try String(contentsOf: dst.appendingPathComponent("a.txt"), encoding: .utf8) == "new-a")
        #expect(try String(contentsOf: dst.appendingPathComponent("sub/b.txt"), encoding: .utf8) == "keep-b")
    }
}

@Suite("윈도우 전송 폴더 가져오기")
struct WindowsImporterTests {
    static func makePackage(_ root: URL) throws {
        try makeTree(root, [
            "games/Sampler/Sampler.exe": "exe", "games/Sampler/Sampler_Data/app.info": "SampleDev\nSampler",
            "games/Sampler/UnityCrashHandler64.exe": "",
            "saves/Sampler/AppData/LocalLow/SampleDev/Sampler/save.dat": "win-save",
            "registry/Sampler-1.reg": "Windows Registry Editor Version 5.00",
            "saves/_extra/Documents/My Games/Other/x.sav": "extra",
        ])
        let manifest = TransferManifest(createdAt: "2026-12-06T00:00:00Z", games: [
            .init(name: "Sampler", title: "Sampler's bad day", engine: "unity", folder: "games/Sampler",
                  saves: [.init(profilePath: "AppData/LocalLow/SampleDev/Sampler", package: "saves/Sampler/AppData/LocalLow/SampleDev/Sampler")],
                  registry: [.init(key: "HKCU\\Software\\SampleDev\\Sampler", file: "registry/Sampler-1.reg")]),
        ], extraSaves: [.init(profilePath: "Documents/My Games/Other", package: "saves/_extra/Documents/My Games/Other")])
        try JSONFile.write(manifest, to: root.appendingPathComponent("manifest.json"))
    }

    @Test func importsGameSavesRegistryAndRegisters() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try Self.makePackage(package)
        let fake = FakeProcessRunner()
        let importer = WindowsImporter(paths: home.paths, runner: fake)

        let report = try importer.run(package: package, options: .init(bottle: "jp"))
        let game = try #require(report.games.first)
        #expect(game.gameID == "sampler-s-bad-day")
        #expect(game.exe == "~/games/Sampler/Sampler.exe")
        #expect(game.copiedFiles == 3)
        #expect(game.saveFiles == 1)
        #expect(game.registryKeys == ["HKCU\\Software\\SampleDev\\Sampler"])
        #expect(game.warnings.contains { $0.contains("tequila renderer jp dxvk") })
        #expect(report.extraSaveFiles == 1)

        let saves = home.paths.savesDir("jp")
        #expect(try String(contentsOf: saves.appendingPathComponent("AppData/LocalLow/SampleDev/Sampler/save.dat"), encoding: .utf8) == "win-save")
        #expect(FileOps.exists(saves.appendingPathComponent("Documents/My Games/Other/x.sav")))
        #expect(FileOps.exists(home.paths.gamesDir.appendingPathComponent("Sampler/Sampler_Data/app.info")))

        let regedit = try #require(fake.requests.first { $0.arguments.first == "regedit" })
        #expect(regedit.arguments[1] == "/S")
        #expect(regedit.arguments[2].hasPrefix("Z:\\") && regedit.arguments[2].hasSuffix("\\registry\\Sampler-1.reg"))
        #expect(fake.requests.contains { $0.arguments == ["-w"] })

        let profile = try GameStore(paths: home.paths).get("sampler-s-bad-day")
        #expect(profile.bottle == "jp" && profile.title == "Sampler's bad day")

        // 두 번째: 이미 있는 파일은 건너뛰고 게임도 다시 등록하지 않는다
        let again = try importer.run(package: package, options: .init(bottle: "jp"))
        #expect(again.games[0].alreadyRegistered)
        #expect(again.games[0].copiedFiles == 0 && again.games[0].saveFiles == 0)
        #expect(again.games[0].skippedFiles == 4)
        #expect(try GameStore(paths: home.paths).all().count == 1)
    }

    @Test func packageWithoutGamesUsesFolderAlreadyInGamesDir() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try Self.makePackage(package)
        // games/만 빼고 옮긴 전송 폴더
        try FileManager.default.removeItem(at: package.appendingPathComponent("games"))

        // 게임 폴더가 아직 없으면: 세이브·레지스트리만 넣고 등록은 안 한다
        let first = try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(package: package, options: .init(bottle: "jp"))
        #expect(first.games[0].gameID == nil)
        #expect(first.games[0].saveFiles == 1)
        #expect(first.games[0].registryKeys.count == 1)
        #expect(first.games[0].warnings.count == 1)
        #expect(first.games[0].warnings[0].contains("세이브는 넣었습니다"))

        // 맥에서 다시 받아 ~/games/Sampler에 풀어 둔 뒤 다시 import하면 등록된다
        try makeTree(home.paths.gamesDir.appendingPathComponent("Sampler"), ["Sampler.exe": "", "Sampler_Data/": ""])
        let second = try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(package: package, options: .init(bottle: "jp"))
        #expect(second.games[0].gameID == "sampler-s-bad-day")
        #expect(second.games[0].exe == "~/games/Sampler/Sampler.exe")
        #expect(second.games[0].copiedFiles == 0)
        #expect(!second.games[0].warnings.contains { $0.contains("찾지 못해") })
    }

    /// 구글 드라이브를 거쳐 이름이 바뀐 전송 폴더 + DLsite에서 다시 받아 ~/games/RJ.../<이름>에 푼 게임
    @Test func driveMangledPackageAndNestedGameFolder() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try makeTree(package, [
            "saves/Sampler_s bad day/AppData/LocalLow/SampleDev/Sampler_s bad day/save.dat": "win-save",
            "registry/Sampler_s bad day-1.reg": "Windows Registry Editor Version 5.00",
            "gamesaves/g01-1/file1.rpgsave": "mv-save",
            "gamesaves/g01-2": "config",
        ])
        let manifest = TransferManifest(games: [
            .init(name: "Sampler's bad day", engine: "nwjs",
                  saves: [.init(profilePath: "AppData/LocalLow/SampleDev/Sampler's bad day", package: "saves/Sampler's bad day/AppData/LocalLow/SampleDev/Sampler's bad day")],
                  gameSaves: [.init(path: "www/save", package: "gamesaves/g01-1"), .init(path: "config.rpgsave", package: "gamesaves/g01-2", isFile: true)],
                  registry: [.init(key: "HKCU\\Software\\SampleDev\\Sampler's bad day", file: "registry/Sampler's bad day-1.reg")]),
        ])
        try JSONFile.write(manifest, to: package.appendingPathComponent("manifest.json"))
        let nested = home.paths.gamesDir.appendingPathComponent("RJ01234567/Sampler's bad day")
        try makeTree(nested, ["Game.exe": "", "www/index.html": ""])

        let importer = WindowsImporter(paths: home.paths, runner: FakeProcessRunner())
        let located = importer.locateGameDir(manifest.games[0])
        #expect(located.nested && located.url.resolvingSymlinksInPath().path == nested.resolvingSymlinksInPath().path)
        let game = try #require(try importer.run(package: package, options: .init(bottle: "jp")).games.first)
        #expect(game.warnings.isEmpty)
        #expect(game.saveFiles == 1 && game.gameSaveFiles == 2)
        #expect(game.registryKeys.count == 1)
        #expect(game.exe == "~/games/RJ01234567/Sampler's bad day/Game.exe")
        #expect(game.gameID == "sampler-s-bad-day")
        #expect(try String(contentsOf: nested.appendingPathComponent("www/save/file1.rpgsave"), encoding: .utf8) == "mv-save")
        #expect(try String(contentsOf: nested.appendingPathComponent("config.rpgsave"), encoding: .utf8) == "config")
        #expect(FileOps.exists(home.paths.savesDir("jp").appendingPathComponent("AppData/LocalLow/SampleDev/Sampler's bad day/save.dat")))
    }

    @Test func nonLatinTitleUsesRJFolderForID() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try makeTree(package, [:])
        try JSONFile.write(TransferManifest(games: [.init(name: "예시 게임 둘")]), to: package.appendingPathComponent("manifest.json"))
        try makeTree(home.paths.gamesDir.appendingPathComponent("RJ01000001/예시 게임 둘"), ["Game.exe": ""])
        let game = try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(package: package, options: .init(bottle: "jp")).games[0]
        #expect(game.gameID == "rj01000001")
    }

    /// 윈도우 `예시 게임 하나/Game_KR/Game_KR/www/save` ↔ 맥 `~/games/RJ01000002/Game_KR/Game_KR`
    @Test func differentFolderNameIsFoundBySaveLocation() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try makeTree(package, ["gamesaves/g01-1/file1.rpgsave": "kr-save"])
        try JSONFile.write(TransferManifest(games: [
            .init(name: "예시 게임 하나", engine: "rpgmaker-mv", gameSaves: [.init(path: "Game_KR/Game_KR/www/save", package: "gamesaves/g01-1")]),
        ]), to: package.appendingPathComponent("manifest.json"))
        let mac = home.paths.gamesDir.appendingPathComponent("RJ01000002")
        try makeTree(mac, ["Game_KR/Game_KR/Game.exe": "", "Game_KR/Game_KR/www/index.html": ""])
        // www만 있는 다른 MV 게임은 후보가 아니다
        try makeTree(home.paths.gamesDir.appendingPathComponent("RJ0000/Other"), ["Game.exe": "", "www/index.html": ""])

        let game = try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(package: package, options: .init(bottle: "jp")).games[0]
        #expect(game.warnings.isEmpty)
        #expect(game.gameID == "rj01000002")
        #expect(game.gameSaveFiles == 1)
        #expect(FileOps.exists(mac.appendingPathComponent("Game_KR/Game_KR/www/save/file1.rpgsave")))
    }

    @Test func existingRegistryKeyIsKeptUnlessUpdate() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try Self.makePackage(package)
        try "WINE REGISTRY Version 2\n\n[Software\\\\SampleDev\\\\Sampler\\\\Sub] 1700000000\n\"a\"=dword:00000001\n\n"
            .write(to: home.paths.prefixDir("jp").appendingPathComponent("user.reg"), atomically: true, encoding: .utf8)
        let fake = FakeProcessRunner()
        let kept = try WindowsImporter(paths: home.paths, runner: fake).run(package: package, options: .init(bottle: "jp"))
        #expect(kept.games[0].registrySkipped == ["HKCU\\Software\\SampleDev\\Sampler"])
        #expect(kept.games[0].registryKeys.isEmpty)
        #expect(!fake.requests.contains { $0.arguments.first == "regedit" })

        let updated = try WindowsImporter(paths: home.paths, runner: fake).run(package: package, options: .init(bottle: "jp", replaceOlder: true))
        #expect(updated.games[0].registryKeys.count == 1)
    }

    @Test func missingGameFolderWarnsAboutGameSaves() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try makeTree(package, ["gamesaves/g01-1/file1.rpgsave": "mv-save"])
        try JSONFile.write(TransferManifest(games: [.init(name: "MV", gameSaves: [.init(path: "www/save", package: "gamesaves/g01-1")])]),
                           to: package.appendingPathComponent("manifest.json"))
        let game = try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(package: package, options: .init(bottle: "jp")).games[0]
        #expect(game.warnings.count == 1)
        #expect(!game.warnings[0].contains("세이브는 넣었습니다"))
        #expect(game.warnings[0].contains("1개는 넣지 못했습니다"))
    }

    @Test func ambiguousExeAsksAndCanSkip() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try makeTree(package, ["games/Pack/Alpha.exe": "", "games/Pack/Beta.exe": ""])
        try JSONFile.write(TransferManifest(games: [.init(name: "Pack", folder: "games/Pack")]), to: package.appendingPathComponent("manifest.json"))
        let asked = Collector()
        let report = try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(
            package: package,
            options: .init(bottle: "jp") { _, candidates in
                for c in candidates { asked.add(c.relativePath) }
                return nil
            }
        )
        #expect(asked.items == ["Alpha.exe", "Beta.exe"])
        #expect(report.games[0].gameID == nil)
        #expect(try GameStore(paths: home.paths).all().isEmpty)
    }

    @Test func missingBottleIsUserError() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try Self.makePackage(package)
        #expect(throws: TequilaError.self) {
            try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).run(package: package, options: .init(bottle: "nope"))
        }
    }
}

@Suite("가져오기 미리보기")
struct ImportPreviewTests {
    @Test func previewDoesNotChangeAnythingAndReflectsState() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try WindowsImporterTests.makePackage(package)
        let importer = WindowsImporter(paths: home.paths, runner: FakeProcessRunner())

        let before = try importer.preview(package: package, bottle: "jp")
        let g = try #require(before.games.first)
        #expect(g.title == "Sampler's bad day" && g.engine == "unity")
        #expect(g.hasSource && !g.destinationExists && g.registeredID == nil)
        #expect(g.candidates.map(\.relativePath) == ["Sampler.exe"] && !g.ambiguous)
        #expect(g.saves == 1 && g.registry == 1 && g.missing == 0)
        #expect(before.extraSaves == 1)
        #expect(!FileOps.exists(home.paths.gamesDir.appendingPathComponent("Sampler")))

        _ = try importer.run(package: package, options: .init(bottle: "jp"))
        let after = try #require(try importer.preview(package: package, bottle: "jp").games.first)
        #expect(after.destinationExists)
        #expect(after.registeredID == "sampler-s-bad-day")
        #expect(after.candidates.isEmpty)
    }

    @Test func ambiguousAndMissingFiles() throws {
        let home = try WineLauncherTests.makeHome()
        let package = home.url.appendingPathComponent("transfer")
        try makeTree(package, ["games/Pack/Alpha.exe": "", "games/Pack/Beta.exe": ""])
        try JSONFile.write(TransferManifest(games: [.init(
            name: "Pack", folder: "games/Pack",
            saves: [.init(profilePath: "AppData/Roaming/Pack", package: "saves/Pack/AppData/Roaming/Pack")]
        )]), to: package.appendingPathComponent("manifest.json"))
        let g = try #require(try WindowsImporter(paths: home.paths, runner: FakeProcessRunner()).preview(package: package, bottle: "jp").games.first)
        #expect(g.ambiguous && g.candidates.count == 2)
        #expect(g.missing == 1)
    }
}
