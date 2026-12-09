import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import TequilaKit

/// 테스트용 PE 파일·이미지 만들기
enum SyntheticPE {
    /// 단색 정사각형 PNG
    static func png(size: Int) -> Data {
        let context = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 0.9, green: 0.3, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        return GameIconImage.pngData(from: context.makeImage()!)!
    }

    /// 32비트 DIB 아이콘 이미지 (BITMAPINFOHEADER + BGRA 픽셀 + AND 마스크). 실제 exe에 가장 흔한 형식
    static func dib(size: Int) -> Data {
        var d = Data()
        d.appendLE(UInt32(40))
        d.appendLE(UInt32(size))
        d.appendLE(UInt32(size * 2)) // XOR + AND 높이
        d.appendLE(UInt16(1))
        d.appendLE(UInt16(32))
        d.appendLE(UInt32(0))
        d.appendLE(UInt32(0))
        for _ in 0..<4 { d.appendLE(UInt32(0)) }
        for _ in 0..<(size * size) { d.append(contentsOf: [0x10, 0x80, 0xF0, 0xFF]) }
        let maskRow = ((size + 31) / 32) * 4
        d.append(Data(count: maskRow * size))
        return d
    }

    struct Icon {
        let id: UInt16
        let width: Int
        let image: Data
    }

    /// .rsrc에 RT_ICON들과 RT_GROUP_ICON 하나가 든 최소 PE. 파일은 마지막 리소스 바이트에서 끝난다
    static func make(icons: [Icon], pe32Plus: Bool = true, groupIDs: [UInt16]? = nil) -> Data {
        let rsrcRVA: UInt32 = 0x1000
        let rsrcFileOffset = 0x200

        // 그룹 데이터 (GRPICONDIR)
        var group = Data()
        group.appendLE(UInt16(0))
        group.appendLE(UInt16(1))
        let ids = groupIDs ?? icons.map(\.id)
        group.appendLE(UInt16(ids.count))
        for id in ids {
            let icon = icons.first { $0.id == id }
            let w = UInt8(truncatingIfNeeded: icon?.width ?? 16)
            group.append(contentsOf: [w, w, 0, 0])
            group.appendLE(UInt16(1))
            group.appendLE(UInt16(32))
            group.appendLE(UInt32(icon?.image.count ?? 0))
            group.appendLE(id)
        }

        // 디렉터리 배치: 루트(2) → 종류별 이름 디렉터리 → 언어 디렉터리 → 데이터 항목 → 페이로드
        func dirSize(_ n: Int) -> Int { 16 + n * 8 }
        let root = 0
        let iconNames = root + dirSize(2)
        let groupNames = iconNames + dirSize(icons.count)
        var cursor = groupNames + dirSize(1)
        let iconLangs = icons.indices.map { _ -> Int in defer { cursor += dirSize(1) }; return cursor }
        let groupLang = cursor; cursor += dirSize(1)
        let iconEntries = icons.indices.map { _ -> Int in defer { cursor += 16 }; return cursor }
        let groupEntry = cursor; cursor += 16
        let iconPayloads = icons.map { icon -> Int in defer { cursor += icon.image.count }; return cursor }
        let groupPayload = cursor; cursor += group.count

        var rsrc = Data(count: cursor)
        func put32(_ value: UInt32, _ at: Int) {
            for k in 0..<4 { rsrc[at + k] = UInt8((value >> UInt32(8 * k)) & 0xFF) }
        }
        func put16(_ value: UInt16, _ at: Int) {
            rsrc[at] = UInt8(value & 0xFF); rsrc[at + 1] = UInt8(value >> 8)
        }
        func directory(_ at: Int, _ entries: [(id: UInt32, target: Int, isDir: Bool)]) {
            put16(UInt16(entries.count), at + 14)
            for (i, e) in entries.enumerated() {
                put32(e.id, at + 16 + i * 8)
                put32(UInt32(e.target) | (e.isDir ? 0x8000_0000 : 0), at + 16 + i * 8 + 4)
            }
        }
        func dataEntry(_ at: Int, payload: Int, size: Int) {
            put32(rsrcRVA + UInt32(payload), at)
            put32(UInt32(size), at + 4)
        }
        directory(root, [(3, iconNames, true), (14, groupNames, true)])
        directory(iconNames, icons.enumerated().map { (UInt32($1.id), iconLangs[$0], true) })
        directory(groupNames, [(1, groupLang, true)])
        for i in icons.indices {
            directory(iconLangs[i], [(0x409, iconEntries[i], false)])
            dataEntry(iconEntries[i], payload: iconPayloads[i], size: icons[i].image.count)
            rsrc.replaceSubrange(iconPayloads[i]..<(iconPayloads[i] + icons[i].image.count), with: icons[i].image)
        }
        directory(groupLang, [(0x409, groupEntry, false)])
        dataEntry(groupEntry, payload: groupPayload, size: group.count)
        rsrc.replaceSubrange(groupPayload..<(groupPayload + group.count), with: group)

        // 헤더
        var file = Data(count: rsrcFileOffset)
        func h16(_ v: UInt16, _ at: Int) { file[at] = UInt8(v & 0xFF); file[at + 1] = UInt8(v >> 8) }
        func h32(_ v: UInt32, _ at: Int) { for k in 0..<4 { file[at + k] = UInt8((v >> UInt32(8 * k)) & 0xFF) } }
        h16(0x5A4D, 0)
        let lfanew = 0x40
        h32(UInt32(lfanew), 0x3C)
        h32(0x0000_4550, lfanew)
        let coff = lfanew + 4
        let optionalSize = pe32Plus ? 240 : 224
        h16(pe32Plus ? 0x8664 : 0x014C, coff)
        h16(1, coff + 2)
        h16(UInt16(optionalSize), coff + 16)
        h16(0x22, coff + 18)
        let optional = coff + 20
        h16(pe32Plus ? 0x20B : 0x10B, optional)
        let (countOffset, dirs) = pe32Plus ? (108, 112) : (92, 96)
        h32(16, optional + countOffset)
        h32(rsrcRVA, optional + dirs + 16)
        h32(UInt32(rsrc.count), optional + dirs + 20)
        let section = optional + optionalSize
        for (k, c) in ".rsrc".utf8.enumerated() { file[section + k] = c }
        h32(UInt32(rsrc.count), section + 8)
        h32(rsrcRVA, section + 12)
        h32(UInt32(rsrc.count), section + 16)
        h32(UInt32(rsrcFileOffset), section + 20)
        return file + rsrc
    }
}

private func imageSize(_ data: Data) -> (Int, Int)? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
    return (image.width, image.height)
}

private func isPNG(_ data: Data) -> Bool { data.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) }

@Suite("게임 아이콘")
struct GameIconTests {
    @Test(arguments: [true, false])
    func extractsPNGIconFromPE(pe32Plus: Bool) throws {
        let pe = SyntheticPE.make(icons: [.init(id: 1, width: 48, image: SyntheticPE.png(size: 48))], pe32Plus: pe32Plus)
        let ico = try #require(PEIconExtractor.icoData(fromPE: pe))
        // ICONDIR: 예약 0, 종류 1(아이콘), 1개
        #expect(ico.prefix(6) == Data([0, 0, 1, 0, 1, 0]))
        let png = try #require(GameIconImage.pngData(fromImage: ico))
        #expect(isPNG(png))
        let size = try #require(imageSize(png))
        #expect(size == (48, 48))
    }

    /// DIB 프레임도 읽고, 여러 프레임 중 가장 큰 것을 고른다
    @Test func picksLargestFrameIncludingDIB() throws {
        let pe = SyntheticPE.make(icons: [
            .init(id: 1, width: 16, image: SyntheticPE.dib(size: 16)),
            .init(id: 2, width: 32, image: SyntheticPE.dib(size: 32)),
            .init(id: 7, width: 24, image: SyntheticPE.png(size: 24)),
        ])
        let ico = try #require(PEIconExtractor.icoData(fromPE: pe))
        #expect(ico[4] == 3)
        let png = try #require(GameIconImage.pngData(fromImage: ico))
        let size = try #require(imageSize(png))
        #expect(size == (32, 32))
    }

    /// 그룹이 가리키는 RT_ICON이 없으면 그 항목만 빼고, 하나도 없으면 nil
    @Test func missingIconEntries() throws {
        let icon = SyntheticPE.Icon(id: 1, width: 32, image: SyntheticPE.png(size: 32))
        let partial = SyntheticPE.make(icons: [icon], groupIDs: [9, 1])
        let ico = try #require(PEIconExtractor.icoData(fromPE: partial))
        #expect(ico[4] == 1)
        #expect(PEIconExtractor.icoData(fromPE: SyntheticPE.make(icons: [icon], groupIDs: [9])) == nil)
    }

    @Test func malformedInputReturnsNil() {
        #expect(PEIconExtractor.icoData(fromPE: Data()) == nil)
        #expect(PEIconExtractor.icoData(fromPE: Data("MZ".utf8)) == nil)
        #expect(PEIconExtractor.icoData(fromPE: Data(repeating: 0xFF, count: 4096)) == nil)
        #expect(GameIconImage.pngData(fromImage: Data()) == nil)
        #expect(GameIconImage.pngData(fromImage: Data("not an image".utf8)) == nil)

        // 어디서 잘라도 nil (파일이 마지막 리소스 바이트에서 끝나므로)
        let pe = SyntheticPE.make(icons: [.init(id: 1, width: 16, image: SyntheticPE.png(size: 16))])
        for length in stride(from: 0, to: pe.count, by: 3) {
            #expect(PEIconExtractor.icoData(fromPE: pe.prefix(length)) == nil, "길이 \(length)")
        }
        // 0이 아닌 시작 인덱스의 Data 조각도 제대로 읽는다
        #expect(PEIconExtractor.icoData(fromPE: (Data([1, 2, 3]) + pe).dropFirst(3)) != nil)
    }

    /// 무작위로 바이트를 망가뜨려도 죽지 않는다
    @Test func corruptedInputDoesNotCrash() {
        let pe = SyntheticPE.make(icons: [
            .init(id: 1, width: 16, image: SyntheticPE.dib(size: 16)),
            .init(id: 2, width: 32, image: SyntheticPE.png(size: 32)),
        ])
        var rng = SplitMix64(seed: 0x7E9_1A)
        for _ in 0..<2000 {
            var copy = pe
            for _ in 0..<Int(rng.next() % 8 + 1) {
                let at = Int(rng.next() % UInt64(copy.count))
                copy[at] = UInt8(truncatingIfNeeded: rng.next())
            }
            if let ico = PEIconExtractor.icoData(fromPE: copy) {
                _ = GameIconImage.pngData(fromImage: ico)
            }
        }
    }

    @Test func nwjsIconFromPackageJSON() throws {
        let home = try TempHome()
        let mv = home.paths.gamesDir.appendingPathComponent("MV")
        try makeTree(mv, [
            "Game.exe": "", "nw.dll": "",
            "package.json": #"{"name":"","main":"www/index.html","window":{"title":"","icon":"www/icon/custom.png"}}"#,
        ])
        try FileManager.default.createDirectory(at: mv.appendingPathComponent("www/icon"), withIntermediateDirectories: true)
        try SyntheticPE.png(size: 40).write(to: mv.appendingPathComponent("www/icon/custom.png"))
        let game = GameProfile(id: "mv", bottle: "b", exe: "~/games/MV/Game.exe", launcher: .nwjs)
        #expect(GameIconSource.resolve(for: game, paths: home.paths) == .image(mv.appendingPathComponent("www/icon/custom.png").standardizedFileURL))
        // 실행 방식이 wine이어도 NW.js 게임 폴더면 같은 아이콘
        var wine = game
        wine.launcher = .wine
        #expect(GameIconSource.resolve(for: wine, paths: home.paths)?.url.lastPathComponent == "custom.png")

        let url = try #require(GameIconStore(paths: home.paths).iconPNG(for: game))
        #expect(url == home.paths.cacheDir.appendingPathComponent("icons/mv.png"))
        #expect(imageSize(try Data(contentsOf: url)) ?? (0, 0) == (40, 40))
    }

    @Test func nwjsIconFallbacks() throws {
        let home = try TempHome()
        // window.icon이 없으면 MZ의 icon/icon.png
        let mz = home.url.appendingPathComponent("MZ")
        try makeTree(mz, ["nw.dll": "", "package.json": #"{"name":"","main":"index.html"}"#, "icon/icon.png": ""])
        #expect(GameIconSource.nwjsIcon(appDir: mz)?.path.hasSuffix("MZ/icon/icon.png") == true)
        // 게임 폴더 밖을 가리키는 window.icon은 무시
        let evil = home.url.appendingPathComponent("Evil")
        try makeTree(evil, ["package.json": #"{"window":{"icon":"../MZ/icon/icon.png"}}"#])
        #expect(GameIconSource.nwjsIcon(appDir: evil) == nil)
        // window.icon 파일이 없으면 흔한 위치
        let mv = home.url.appendingPathComponent("MV")
        try makeTree(mv, ["package.json": #"{"window":{"icon":"missing.png"}}"#, "www/icon/icon.png": ""])
        #expect(GameIconSource.nwjsIcon(appDir: mv)?.path.hasSuffix("MV/www/icon/icon.png") == true)
    }

    @Test func windowsPathMapsIntoPrefix() throws {
        let home = try TempHome()
        let game = GameProfile(id: "g", bottle: "main", exe: #"C:\Program Files\Game\game.exe"#)
        #expect(GameIconSource.executableURL(for: game, paths: home.paths)?.path
            == home.paths.prefixDir("main").appendingPathComponent("drive_c/Program Files/Game/game.exe").path)
        let d = GameProfile(id: "d", bottle: "main", exe: #"D:\x.exe"#)
        #expect(GameIconSource.executableURL(for: d, paths: home.paths)?.path
            == home.paths.prefixDir("main").appendingPathComponent("dosdevices/d:/x.exe").path)
        let relative = GameProfile(id: "r", bottle: "main", exe: "game.exe")
        #expect(GameIconSource.executableURL(for: relative, paths: home.paths) == nil)

        // prefix 안 exe에서 아이콘을 꺼낸다
        let exe = home.paths.prefixDir("main").appendingPathComponent("drive_c/Program Files/Game/game.exe")
        try FileManager.default.createDirectory(at: exe.deletingLastPathComponent(), withIntermediateDirectories: true)
        try SyntheticPE.make(icons: [.init(id: 1, width: 32, image: SyntheticPE.png(size: 32))]).write(to: exe)
        #expect(GameIconStore(paths: home.paths).iconPNG(for: game) != nil)
    }

    @Test func cacheInvalidatesByModificationDate() throws {
        let home = try TempHome()
        let exe = home.paths.gamesDir.appendingPathComponent("Game/game.exe")
        try FileManager.default.createDirectory(at: exe.deletingLastPathComponent(), withIntermediateDirectories: true)
        try SyntheticPE.make(icons: [.init(id: 1, width: 16, image: SyntheticPE.png(size: 16))]).write(to: exe)
        let past = Date(timeIntervalSinceNow: -3600)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: exe.path)

        let store = GameIconStore(paths: home.paths)
        let game = GameProfile(id: "game", bottle: "b", exe: "~/games/Game/game.exe")
        let first = try #require(store.iconPNG(for: game))
        #expect(imageSize(try Data(contentsOf: first)) ?? (0, 0) == (16, 16))

        // exe 내용만 바꾸고 시각은 예전 그대로면 캐시를 쓴다
        try SyntheticPE.make(icons: [.init(id: 1, width: 64, image: SyntheticPE.png(size: 64))]).write(to: exe)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: exe.path)
        #expect(imageSize(try Data(contentsOf: try #require(store.iconPNG(for: game)))) ?? (0, 0) == (16, 16))

        // exe가 캐시보다 새로우면 다시 만든다
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: exe.path)
        #expect(imageSize(try Data(contentsOf: try #require(store.iconPNG(for: game)))) ?? (0, 0) == (64, 64))

        // 아이콘 없는 exe로 바뀌면 nil, PNG도 지운다
        try Data("MZ not really".utf8).write(to: exe)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 120)], ofItemAtPath: exe.path)
        #expect(store.iconPNG(for: game) == nil)
        #expect(!FileOps.exists(store.cacheFile(for: "game")))
        #expect(store.iconPNG(for: game) == nil)

        // 다른 exe를 가리키면 시각과 상관없이 다시 만든다
        let other = home.paths.gamesDir.appendingPathComponent("Game/other.exe")
        try SyntheticPE.make(icons: [.init(id: 1, width: 24, image: SyntheticPE.png(size: 24))]).write(to: other)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: other.path)
        var moved = game
        moved.exe = other.path
        #expect(imageSize(try Data(contentsOf: try #require(store.iconPNG(for: moved)))) ?? (0, 0) == (24, 24))

        // exe가 없으면 nil
        moved.exe = "~/games/Game/none.exe"
        #expect(store.iconPNG(for: moved) == nil)
    }

    static let notepad = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Application Support/tequila/runtimes/staging-11.23/Wine Staging.app/Contents/Resources/wine/lib/wine/x86_64-windows/notepad.exe"
    )

    /// 실제 PE (Wine 내장 notepad.exe). 런타임이 설치된 기기에서만
    @Test(.enabled(if: FileManager.default.fileExists(atPath: GameIconTests.notepad.path)))
    func realNotepadIcon() throws {
        let data = try Data(contentsOf: Self.notepad, options: .alwaysMapped)
        let ico = try #require(PEIconExtractor.icoData(fromPE: data))
        let png = try #require(GameIconImage.pngData(fromImage: ico))
        let size = try #require(imageSize(png))
        #expect(size.0 >= 32 && size.0 == size.1)
    }
}

/// 테스트용 결정적 난수
struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
