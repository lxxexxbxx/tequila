import Foundation
import Testing
@testable import TequilaKit

@Suite("압축 파일로 추가·설치 진행 문구")
struct ArchiveAddTests {
    @Test func recognizesArchives() {
        for name in ["a.zip", "B.ZIP", "c.tar.gz", "d.7z", "e.rar", "f.lzh"] {
            #expect(ArchiveExtractor.isArchive(URL(fileURLWithPath: "/x/\(name)")))
        }
        #expect(!ArchiveExtractor.isArchive(URL(fileURLWithPath: "/x/Game.exe")))
        #expect(!ArchiveExtractor.isArchive(URL(fileURLWithPath: "/x/zip")))
    }

    @Test func destinationSkipsNonEmptyFolders() throws {
        let home = try TempHome()
        let games = home.paths.gamesDir
        let archive = URL(fileURLWithPath: "/dl/RJ01.zip")
        #expect(ArchiveExtractor.availableDestination(for: archive, gamesDirectory: games).lastPathComponent == "RJ01")

        let fm = FileManager.default
        try fm.createDirectory(at: games.appendingPathComponent("RJ01"), withIntermediateDirectories: true)
        try Data().write(to: games.appendingPathComponent("RJ01/.DS_Store"))
        #expect(ArchiveExtractor.availableDestination(for: archive, gamesDirectory: games).lastPathComponent == "RJ01") // 비어 있으면 그대로

        try Data().write(to: games.appendingPathComponent("RJ01/Game.exe"))
        try fm.createDirectory(at: games.appendingPathComponent("RJ01 2/x"), withIntermediateDirectories: true)
        #expect(ArchiveExtractor.availableDestination(for: archive, gamesDirectory: games).lastPathComponent == "RJ01 3")
    }

    @Test func suggestedTitleUsesSingleTopFolder() throws {
        let home = try TempHome()
        let dest = home.url.appendingPathComponent("RJ01", isDirectory: true)
        // NFD로 저장된 이름도 NFC로 돌려준다
        let decomposed = "ガール".decomposedStringWithCanonicalMapping
        try FileManager.default.createDirectory(at: dest.appendingPathComponent(decomposed), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dest.appendingPathComponent("__MACOSX"), withIntermediateDirectories: true)
        #expect(ArchiveExtractor.suggestedTitle(in: dest) == "ガール")
        try Data().write(to: dest.appendingPathComponent("readme.txt"))
        #expect(ArchiveExtractor.suggestedTitle(in: dest) == "RJ01")
    }

    @Test func extractsZipAndFindsGame() throws {
        let home = try TempHome()
        let src = home.url.appendingPathComponent("src/My Game", isDirectory: true)
        try FileManager.default.createDirectory(at: src.appendingPathComponent("My Game_Data"), withIntermediateDirectories: true)
        try Data("MZ".utf8).write(to: src.appendingPathComponent("My Game.exe"))
        try Data("MZ".utf8).write(to: src.appendingPathComponent("UnityCrashHandler64.exe"))
        let zip = home.url.appendingPathComponent("game.zip")
        let runner = LiveProcessRunner(scratchDirectory: home.paths.tmpDir)
        let made = try runner.run(ProcessRequest(executable: "/usr/bin/ditto", arguments: ["-c", "-k", "--keepParent", src.path, zip.path]))
        #expect(made.succeeded)

        let dest = ArchiveExtractor.availableDestination(for: zip, gamesDirectory: home.paths.gamesDir)
        try ArchiveExtractor(runner: runner).extract(archive: zip, destination: dest, encoding: "utf-8")
        let title = ArchiveExtractor.suggestedTitle(in: dest)
        #expect(title == "My Game")
        #expect(ExeFinder.candidates(in: dest, title: title).first?.relativePath == "My Game/My Game.exe")
    }

    @Test func failedConversionRemovesNewFolderAndExplains() throws {
        let home = try TempHome()
        let archive = home.url.appendingPathComponent("a.zip")
        try Data("PK".utf8).write(to: archive)
        let runner = FakeProcessRunner()
        runner.responder = { _ in ProcessResult(exitCode: 1, stderr: "tar: Pathname cannot be converted from CP949 to current locale.") }
        let dest = home.url.appendingPathComponent("out", isDirectory: true)
        do {
            try ArchiveExtractor(runner: runner).extract(archive: archive, destination: dest, encoding: "cp949")
            Issue.record("실패해야 함")
        } catch let error as TequilaError {
            #expect(error.message.contains("다른 인코딩"))
        }
        #expect(!FileOps.exists(dest))

        // 원래 있던 빈 폴더는 남긴다
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        #expect(throws: TequilaError.self) { try ArchiveExtractor(runner: runner).extract(archive: archive, destination: dest, encoding: "cp949") }
        #expect(FileOps.isDirectory(dest))
    }

    @Test func installEventMessages() {
        #expect(InstallEvent.downloading(received: 25, total: 100).fraction == 0.25)
        #expect(InstallEvent.downloading(received: 25, total: 100).message == nil)
        #expect(InstallEvent.extracting.message == "압축 해제 중…")
        #expect(InstallEvent.extracting.fraction == nil)
    }
}
