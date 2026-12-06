import Foundation
import Testing
@testable import TequilaKit

@Suite("일본어 폰트 치환")
struct JapaneseFontsTests {
    @Test func regFileListsAllReplacements() {
        let text = JapaneseFonts.regFile()
        #expect(text.hasPrefix("Windows Registry Editor Version 5.00\r\n"))
        #expect(text.contains("[HKEY_CURRENT_USER\\Software\\Wine\\Fonts\\Replacements]"))
        #expect(text.contains("\"MS Gothic\"=\"Hiragino Sans W3\""))
        #expect(text.contains("\"ＭＳ 明朝\"=\"Hiragino Mincho ProN W3\""))
        #expect(JapaneseFonts.regFile(remove: true).contains("\"MS Gothic\"=-"))
    }

    @Test func regFileIsUTF16WithBOM() {
        let data = JapaneseFonts.regFileData()
        #expect(data.prefix(2) == Data([0xFF, 0xFE]))
        #expect(String(data: data.dropFirst(2), encoding: .utf16LittleEndian) == JapaneseFonts.regFile())
    }

    @Test func zDrivePath() {
        #expect(JapaneseFonts.zDrivePath("/Users/me/a b/x.reg") == "Z:\\Users\\me\\a b\\x.reg")
    }

    @Test func parsesUserRegSection() {
        let text = """
        WINE REGISTRY Version 2
        [Software\\\\Wine\\\\Fonts\\\\Replacements] 1796537178
        #time=1dd8547e887c24e
        "MS Gothic"="Hiragino Sans W3"
        "\\xff2d\\xff33 \\x660e\\x671d"="Hiragino Mincho ProN W3"
        "quote\\"d"="a\\\\b"

        [Software\\\\Wine\\\\Other] 1
        "MS Gothic"="nope"
        """
        let values = FontManager.parseUserReg(text, section: "Software\\\\Wine\\\\Fonts\\\\Replacements")
        #expect(values == ["MS Gothic": "Hiragino Sans W3", "ＭＳ 明朝": "Hiragino Mincho ProN W3", "quote\"d": "a\\b"])
    }

    @Test func applyRunsRegeditThenWaitsForWineserver() throws {
        let home = try WineLauncherTests.makeHome()
        let fake = FakeProcessRunner()
        try FontManager(paths: home.paths, runner: fake).applyJapaneseReplacements(bottle: "jp")
        #expect(fake.requests.count == 2)
        #expect(fake.requests[0].arguments.prefix(2) == ["regedit", "/S"])
        #expect(fake.requests[0].arguments[2].hasPrefix("Z:\\"))
        #expect(fake.requests[0].arguments[2].hasSuffix("\\jp-fonts.reg"))
        #expect(fake.requests[0].environment?["WINEPREFIX"] == home.paths.prefixDir("jp").path)
        #expect(fake.requests[1].arguments == ["-w"])
    }
}

@Suite("압축 해제")
struct ArchiveExtractorTests {
    @Test func defaultDestinationIsNextToArchive() {
        let games = URL(fileURLWithPath: "/Users/me/games")
        let dest = ArchiveExtractor.destination(for: URL(fileURLWithPath: "/d/RJ01234567.zip"), to: nil, currentDirectory: "/x", gamesDirectory: games)
        #expect(dest.path == "/Users/me/games/RJ01234567")
        let tgz = ArchiveExtractor.destination(for: URL(fileURLWithPath: "/d/game.v1.tar.gz"), to: nil, currentDirectory: "/x", gamesDirectory: games)
        #expect(tgz.path == "/Users/me/games/game.v1")
        let rel = ArchiveExtractor.destination(for: URL(fileURLWithPath: "/d/a.zip"), to: "out/game", currentDirectory: "/x", gamesDirectory: games)
        #expect(rel.path == "/x/out/game")
    }

    @Test func argumentsUseHdrcharset() {
        let a = URL(fileURLWithPath: "/a.zip"), d = URL(fileURLWithPath: "/d")
        #expect(ArchiveExtractor.arguments(archive: a, destination: d, encoding: "cp932") == ["--options", "hdrcharset=CP932", "-xf", "/a.zip", "-C", "/d"])
        #expect(ArchiveExtractor.arguments(archive: a, destination: d, encoding: "utf-8") == ["-xf", "/a.zip", "-C", "/d"])
    }

    @Test func extractsShiftJISNamesWithRealBsdtar() throws {
        let home = try TempHome()
        let dest = home.url.appendingPathComponent("out")
        try ArchiveExtractor(runner: LiveProcessRunner(scratchDirectory: home.paths.tmpDir))
            .extract(archive: Fixtures.directory.appendingPathComponent("sjis-names.zip"), destination: dest)
        let files = FileManager.default.enumerator(atPath: dest.path)!.compactMap { $0 as? String }
            .map(\.precomposedStringWithCanonicalMapping)
        #expect(files.contains("ゲーム/セーブデータ/説明書.txt"))
        #expect(files.contains("ゲーム/画像/タイトル①.png"))
        #expect(files.contains("ゲーム/Game.exe"))
    }

    @Test func refusesNonEmptyDestination() throws {
        let home = try TempHome()
        let dest = home.url.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        try Data().write(to: dest.appendingPathComponent("existing"))
        #expect(throws: TequilaError.self) {
            try ArchiveExtractor(runner: FakeProcessRunner())
                .extract(archive: Fixtures.directory.appendingPathComponent("sjis-names.zip"), destination: dest)
        }
    }

    @Test func missingArchiveIsUserError() throws {
        let home = try TempHome()
        do {
            try ArchiveExtractor(runner: FakeProcessRunner()).extract(archive: home.url.appendingPathComponent("none.zip"), destination: home.url.appendingPathComponent("o"))
            Issue.record("오류가 나야 함")
        } catch let e as TequilaError {
            #expect(e.exitCode == 1)
        }
    }
}
