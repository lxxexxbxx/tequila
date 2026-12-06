import Foundation
import Testing
@testable import TequilaKit

@Suite("Wine 레지스트리 파일")
struct WineRegistryFileTests {
    static let userReg = """
    WINE REGISTRY Version 2
    ;; All keys relative to REGISTRY\\\\User\\\\S-1-5-21-0-0-0-1000

    #arch=win64

    [Software\\\\Classes] 1796536337
    #time=1dd8545f3925f52

    [Software\\\\SampleDev\\\\Sampler's bad day] 1796539419
    #time=1dd854d20a2b2d8
    "Language_h3872303031"=dword:00000001
    "blob"=hex:01,02,03,\\
      04,05

    [Software\\\\Wine\\\\Fonts\\\\Replacements] 1796537178
    "MS Gothic"="Hiragino Sans W3"

    [Software\\\\\\x30b2\\x30fc\\x30e0\\\\Save] 1796539000
    "slot1"="a"
    """

    @Test func roundTripsExactly() {
        let reg = WineRegistryFile(parsing: Self.userReg)
        #expect(reg.render() == Self.userReg)
        #expect(reg.sections.count == 4)
        #expect(reg.preamble.hasSuffix("#arch=win64\n\n"))
        #expect(reg.sections[1].name == "Software\\\\SampleDev\\\\Sampler's bad day")
        #expect(reg.sections[1].modified == 0x1dd854d20a2b2d8)
        #expect(reg.sections[1].text.hasSuffix("\\\n  04,05\n\n"))
    }

    @Test func headerWithoutTimeUsesUnixSeconds() {
        let reg = WineRegistryFile(parsing: Self.userReg)
        let save = reg.sections[3]
        #expect(save.modified == 1_796_539_000 * 10_000_000 + 116_444_736_000_000_000)
        #expect(save.displayName == "Software\\ゲーム\\Save")
    }

    @Test func picksOnlyGameKeys() {
        let names = WineRegistryFile(parsing: Self.userReg).sections.filter { WineRegistryFile.isGameKey($0.name) }.map(\.displayName)
        #expect(names == ["Software\\SampleDev\\Sampler's bad day", "Software\\ゲーム\\Save"])
        #expect(!WineRegistryFile.isGameKey("Software"))
        #expect(!WineRegistryFile.isGameKey("Control Panel\\\\Desktop"))
        #expect(!WineRegistryFile.isGameKey("Software\\\\Microsoft\\\\Windows"))
    }

    @Test func mergeKeepsNewerPerKey() {
        var base = WineRegistryFile(parsing: Self.userReg)
        let older = WineRegistryFile.Section(name: "Software\\\\SampleDev\\\\Sampler's bad day", text: "[Software\\\\SampleDev\\\\Sampler's bad day] 1\n\"old\"=dword:0\n", modified: 1)
        let newer = WineRegistryFile.Section(name: "Software\\\\Wine\\\\Fonts\\\\Replacements", text: "[Software\\\\Wine\\\\Fonts\\\\Replacements] 1896537178\n\"x\"=\"y\"", modified: UInt64.max)
        let added = WineRegistryFile.Section(name: "Software\\\\New", text: "[Software\\\\New] 5\n", modified: 5)
        let changed = base.merge([older, newer, added])
        #expect(changed == ["Software\\\\Wine\\\\Fonts\\\\Replacements", "Software\\\\New"])
        let text = base.render()
        #expect(text.contains("\"Language_h3872303031\""))
        #expect(!text.contains("\"old\""))
        #expect(text.contains("\"x\"=\"y\"\n\n[Software\\\\\\x30b2"))
        #expect(text.hasSuffix("\"slot1\"=\"a\"\n\n[Software\\\\New] 5\n\n"))
        // 다시 읽어도 같은 섹션 구성
        #expect(WineRegistryFile(parsing: text).sections.map(\.name) == base.sections.map(\.name))
    }
}

@Suite("세이브 폴더")
struct SaveManagerTests {
    /// prefix에 Wine이 만든 것 같은 사용자 폴더를 둔 보틀
    static func makeHome() throws -> (TempHome, URL) {
        let home = try WineLauncherTests.makeHome()
        let profile = home.paths.prefixDir("jp").appendingPathComponent("drive_c/users/me")
        let fm = FileManager.default
        try fm.createDirectory(at: profile.appendingPathComponent("AppData/LocalLow/SampleDev/Game"), withIntermediateDirectories: true)
        try Data("prefix-save".utf8).write(to: profile.appendingPathComponent("AppData/LocalLow/SampleDev/Game/save.dat"))
        try fm.createDirectory(at: profile.appendingPathComponent("AppData/Roaming/Microsoft"), withIntermediateDirectories: true)
        try fm.createDirectory(at: profile.appendingPathComponent("Saved Games"), withIntermediateDirectories: true)
        // Wine on macOS는 Documents를 맥의 문서 폴더로 링크한다
        let macDocs = home.url.appendingPathComponent("user/Documents")
        try fm.createDirectory(at: macDocs, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: profile.appendingPathComponent("Documents"), withDestinationURL: macDocs)
        return (home, profile)
    }

    static func manager(_ home: TempHome, trashed: Collector = Collector()) -> SaveManager {
        let bin = home.url
        return SaveManager(paths: home.paths, userName: "me", trash: { url in
            // 휴지통 대신 임시 디렉터리 안으로 치운다
            trashed.add(url.lastPathComponent)
            try FileManager.default.moveItem(at: url, to: bin.appendingPathComponent("trash-\(UUID().uuidString)"))
        })
    }

    @Test func linksFoldersAndMovesExistingContent() throws {
        let (home, profile) = try Self.makeHome()
        let saves = home.paths.savesDir("jp")
        #expect(saves.path == home.paths.gamesDir.path + "/saves/jp")

        let result = try Self.manager(home).ensureLinks(bottle: "jp")
        #expect(result.linked == ["AppData", "Saved Games", "Documents"])
        #expect(result.moved == ["AppData"])
        #expect(result.conflicts.isEmpty)
        #expect(try String(contentsOf: saves.appendingPathComponent("AppData/LocalLow/SampleDev/Game/save.dat"), encoding: .utf8) == "prefix-save")
        // prefix 쪽 경로로도 그대로 보인다
        #expect(try String(contentsOf: profile.appendingPathComponent("AppData/LocalLow/SampleDev/Game/save.dat"), encoding: .utf8) == "prefix-save")
        #expect(Self.manager(home).linkStatus(bottle: "jp").allSatisfy { $0.linked })
        // 맥 문서 폴더는 그대로 있다
        #expect(FileOps.isDirectory(home.url.appendingPathComponent("user/Documents")))

        // 두 번째는 아무것도 하지 않는다
        #expect(try Self.manager(home).ensureLinks(bottle: "jp") == SaveManager.LinkResult())
    }

    @Test func carriedSavesWinOverFreshPrefix() throws {
        let (home, profile) = try Self.makeHome()
        // 다른 기기에서 옮겨 온 세이브
        let carried = home.paths.savesDir("jp").appendingPathComponent("AppData/LocalLow/SampleDev/Game")
        try FileManager.default.createDirectory(at: carried, withIntermediateDirectories: true)
        try Data("carried-save".utf8).write(to: carried.appendingPathComponent("save.dat"))

        let trashed = Collector()
        let result = try Self.manager(home, trashed: trashed).ensureLinks(bottle: "jp")
        #expect(result.conflicts == ["AppData/LocalLow/SampleDev/Game/save.dat"])
        #expect(trashed.items == ["AppData"])
        #expect(try String(contentsOf: profile.appendingPathComponent("AppData/LocalLow/SampleDev/Game/save.dat"), encoding: .utf8) == "carried-save")
        // 겹치지 않는 Wine 기본 폴더는 옮겨졌다
        #expect(FileOps.isDirectory(home.paths.savesDir("jp").appendingPathComponent("AppData/Roaming/Microsoft")))
    }

    @Test func noPrefixMeansNothingToDo() throws {
        let home = try TempHome()
        #expect(try SaveManager(paths: home.paths, userName: "me").ensureLinks(bottle: "jp") == SaveManager.LinkResult())
        #expect(!FileOps.exists(home.paths.savesDir("jp")))
    }

    @Test func exportsGameKeysAndImportsNewerOnes() throws {
        let (home, _) = try Self.makeHome()
        let userReg = home.paths.prefixDir("jp").appendingPathComponent("user.reg")
        try WineRegistryFileTests.userReg.write(to: userReg, atomically: true, encoding: .utf8)
        let saves = Self.manager(home)

        let exported = try saves.exportRegistry(bottle: "jp")
        #expect(exported.keys == ["Software\\SampleDev\\Sampler's bad day", "Software\\ゲーム\\Save"])
        #expect(exported.changed == 2)
        #expect(try saves.exportRegistry(bottle: "jp").changed == 0)
        let file = try String(contentsOf: saves.registryFile("jp"), encoding: .utf8)
        #expect(file.contains("\"Language_h3872303031\"=dword:00000001"))
        #expect(!file.contains("Hiragino"))

        // 같은 내용이면 가져올 것이 없고 wineserver도 기다리지 않는다
        var waited = 0
        let none = try saves.importRegistry(bottle: "jp") { waited += 1 }
        #expect(none.isEmpty)
        #expect(waited == 0)

        // 다른 기기에서 더 나중에 저장한 값
        let newer = file.replacingOccurrences(of: "#time=1dd854d20a2b2d8", with: "#time=1dd900000000000")
            .replacingOccurrences(of: "dword:00000001", with: "dword:00000002")
        try newer.write(to: saves.registryFile("jp"), atomically: true, encoding: .utf8)
        let imported = try saves.importRegistry(bottle: "jp") { waited += 1 }
        #expect(imported == ["Software\\SampleDev\\Sampler's bad day"])
        #expect(waited == 1)
        let reg = try String(contentsOf: userReg, encoding: .utf8)
        #expect(reg.contains("\"Language_h3872303031\"=dword:00000002"))
        #expect(reg.contains("Hiragino Sans W3"))  // 다른 키는 그대로
        #expect(FileOps.exists(userReg.deletingLastPathComponent().appendingPathComponent("user.reg.tequila-bak")))

        // 내보내기는 파일의 더 새로운 키를 덮어쓰지 않는다
        try WineRegistryFileTests.userReg.write(to: userReg, atomically: true, encoding: .utf8)
        #expect(try saves.exportRegistry(bottle: "jp").changed == 0)
        #expect(try String(contentsOf: saves.registryFile("jp"), encoding: .utf8).contains("dword:00000002"))
    }
}
