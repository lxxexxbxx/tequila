import CoreGraphics
import Foundation
import ImageIO

// MARK: - PE 리소스에서 아이콘 꺼내기

/// Windows 실행 파일(PE32, PE32+)의 .rsrc에서 아이콘 그룹을 찾아 .ico 파일로 다시 묶는다.
/// 외부 도구 없이 바이트를 직접 읽는다. 깨진 파일이면 nil (범위를 모두 확인하고 죽지 않는다).
public enum PEIconExtractor {
    static let rtIcon: UInt32 = 3
    static let rtGroupIcon: UInt32 = 14
    /// 디렉터리 하나에서 읽을 항목 수 상한 (깨진 파일에서 헛돌지 않게)
    static let maxEntries = 4096

    /// 첫 번째 아이콘 그룹(RT_GROUP_ICON)을 .ico 파일 바이트로. 아이콘이 없거나 깨졌으면 nil
    public static func icoData(fromPE data: Data) -> Data? {
        let reader = ByteReader(data: data)
        guard let resources = resourceSection(reader) else { return nil }
        let rsrc = ResourceTree(reader: reader, image: resources)

        // RT_ICON: id → 이미지 바이트 (언어는 첫 번째 것)
        var icons: [UInt32: Data] = [:]
        for entry in rsrc.entries(at: rsrc.rootOffset) where entry.id == rtIcon {
            guard let names = entry.subdirectory else { continue }
            for name in rsrc.entries(at: names) {
                guard let id = name.id, icons[id] == nil, let payload = rsrc.firstData(of: name) else { continue }
                icons[id] = payload
            }
        }
        guard !icons.isEmpty else { return nil }

        // RT_GROUP_ICON: 디렉터리 순서대로 보고, 실제 이미지가 하나라도 있는 첫 그룹을 쓴다
        for entry in rsrc.entries(at: rsrc.rootOffset) where entry.id == rtGroupIcon {
            guard let names = entry.subdirectory else { continue }
            for name in rsrc.entries(at: names) {
                guard let group = rsrc.firstData(of: name), let ico = buildICO(group: group, icons: icons) else { continue }
                return ico
            }
        }
        return nil
    }

    /// GRPICONDIR + RT_ICON 이미지들 → ICONDIR + ICONDIRENTRY(파일 오프셋) + 이미지
    static func buildICO(group: Data, icons: [UInt32: Data]) -> Data? {
        let g = ByteReader(data: group)
        guard let type = g.u16(2), type == 1, let count = g.u16(4), count > 0 else { return nil }
        var frames: [(header: Data, image: Data)] = []
        for i in 0..<Int(count) {
            let base = 6 + i * 14
            // bWidth, bHeight, bColorCount, bReserved, wPlanes, wBitCount, dwBytesInRes = 12바이트, 그 뒤 nId(2)
            guard let header = g.bytes(base, 12), let id = g.u16(base + 12) else { break }
            guard let image = icons[UInt32(id)], !image.isEmpty else { continue }
            frames.append((header, image))
        }
        guard !frames.isEmpty else { return nil }

        var out = Data()
        out.appendLE(UInt16(0))
        out.appendLE(UInt16(1))
        out.appendLE(UInt16(frames.count))
        var offset = 6 + 16 * frames.count
        for frame in frames {
            // 그룹에 적힌 크기 대신 실제 바이트 수를 쓴다
            out.append(frame.header.prefix(8))
            out.appendLE(UInt32(frame.image.count))
            out.appendLE(UInt32(offset))
            offset += frame.image.count
        }
        for frame in frames { out.append(frame.image) }
        return out
    }

    /// 리소스 디렉터리의 파일 오프셋과, RVA를 파일 오프셋으로 바꾸는 데 쓸 섹션 표
    struct ResourceImage {
        let directoryOffset: Int
        let sections: [Section]

        func fileOffset(rva: UInt32, length: Int) -> Int? {
            for s in sections {
                let span = max(s.virtualSize, s.rawSize)
                guard rva >= s.virtualAddress, UInt64(rva) < UInt64(s.virtualAddress) + UInt64(span) else { continue }
                let delta = Int(rva - s.virtualAddress)
                // 파일에 실제로 있는 부분(raw)을 넘으면 안 된다
                guard delta + length <= Int(s.rawSize) else { return nil }
                return Int(s.rawPointer) + delta
            }
            return nil
        }
    }

    struct Section {
        let virtualAddress: UInt32
        let virtualSize: UInt32
        let rawSize: UInt32
        let rawPointer: UInt32
    }

    static func resourceSection(_ r: ByteReader) -> ResourceImage? {
        guard r.u16(0) == 0x5A4D, let lfanew = r.u32(0x3C).map(Int.init), lfanew > 0 else { return nil } // "MZ"
        guard r.u32(lfanew) == 0x0000_4550 else { return nil } // "PE\0\0"
        let coff = lfanew + 4
        guard let sectionCount = r.u16(coff + 2), let optionalSize = r.u16(coff + 16) else { return nil }
        let optional = coff + 20
        guard let magic = r.u16(optional) else { return nil }
        let countOffset: Int, directories: Int
        switch magic {
        case 0x10B: (countOffset, directories) = (92, 96) // PE32
        case 0x20B: (countOffset, directories) = (108, 112) // PE32+
        default: return nil
        }
        // 데이터 디렉터리 2번이 리소스
        guard let dirCount = r.u32(optional + countOffset), dirCount > 2,
              directories + 3 * 8 <= Int(optionalSize),
              let rva = r.u32(optional + directories + 16), rva != 0,
              let size = r.u32(optional + directories + 20), size != 0 else { return nil }

        let table = optional + Int(optionalSize)
        var sections: [Section] = []
        for i in 0..<Int(sectionCount) {
            let s = table + i * 40
            guard let vsize = r.u32(s + 8), let va = r.u32(s + 12), let rawSize = r.u32(s + 16), let rawPtr = r.u32(s + 20) else { return nil }
            sections.append(Section(virtualAddress: va, virtualSize: vsize, rawSize: rawSize, rawPointer: rawPtr))
        }
        let image = ResourceImage(directoryOffset: 0, sections: sections)
        guard let offset = image.fileOffset(rva: rva, length: 16), r.contains(offset, 16) else { return nil }
        return ResourceImage(directoryOffset: offset, sections: sections)
    }

    /// IMAGE_RESOURCE_DIRECTORY 트리 읽기 (종류 → 이름 → 언어)
    struct ResourceTree {
        let reader: ByteReader
        let image: ResourceImage

        struct Entry {
            /// 숫자 id (이름 문자열 항목이면 nil)
            let id: UInt32?
            /// 하위 디렉터리의 파일 오프셋
            let subdirectory: Int?
            /// 데이터 항목(IMAGE_RESOURCE_DATA_ENTRY)의 파일 오프셋
            let dataEntry: Int?
        }

        var rootOffset: Int { image.directoryOffset }

        func entries(at offset: Int) -> [Entry] {
            guard let named = reader.u16(offset + 12), let ids = reader.u16(offset + 14) else { return [] }
            let count = min(Int(named) + Int(ids), PEIconExtractor.maxEntries)
            var result: [Entry] = []
            for i in 0..<count {
                let e = offset + 16 + i * 8
                guard let name = reader.u32(e), let target = reader.u32(e + 4) else { break }
                let id: UInt32? = name & 0x8000_0000 == 0 ? name : nil
                // 하위 오프셋은 리소스 디렉터리 시작 기준
                let child = image.directoryOffset + Int(target & 0x7FFF_FFFF)
                guard child != offset else { continue }
                if target & 0x8000_0000 != 0 {
                    result.append(Entry(id: id, subdirectory: child, dataEntry: nil))
                } else {
                    result.append(Entry(id: id, subdirectory: nil, dataEntry: child))
                }
            }
            return result
        }

        /// 이름 항목 아래 첫 번째 언어의 데이터 (언어 단계가 없는 파일도 받아 준다)
        func firstData(of entry: Entry) -> Data? {
            if let data = entry.dataEntry { return payload(dataEntry: data) }
            guard let languages = entry.subdirectory else { return nil }
            for language in entries(at: languages) {
                if let data = language.dataEntry, let payload = payload(dataEntry: data) { return payload }
            }
            return nil
        }

        func payload(dataEntry offset: Int) -> Data? {
            guard let rva = reader.u32(offset), let size = reader.u32(offset + 4), size > 0,
                  size < 64 << 20 else { return nil }
            guard let start = image.fileOffset(rva: rva, length: Int(size)) else { return nil }
            return reader.bytes(start, Int(size))
        }
    }
}

/// Data를 범위 확인하며 리틀 엔디언으로 읽는다. 범위를 벗어나면 nil
struct ByteReader {
    let data: Data

    func contains(_ offset: Int, _ length: Int) -> Bool {
        offset >= 0 && length >= 0 && offset <= data.count && length <= data.count - offset
    }

    func u8(_ offset: Int) -> UInt8? {
        guard contains(offset, 1) else { return nil }
        return data[data.startIndex + offset]
    }

    func u16(_ offset: Int) -> UInt16? {
        guard contains(offset, 2) else { return nil }
        let b = data.startIndex + offset
        return UInt16(data[b]) | UInt16(data[b + 1]) << 8
    }

    func u32(_ offset: Int) -> UInt32? {
        guard contains(offset, 4) else { return nil }
        let b = data.startIndex + offset
        return UInt32(data[b]) | UInt32(data[b + 1]) << 8 | UInt32(data[b + 2]) << 16 | UInt32(data[b + 3]) << 24
    }

    func bytes(_ offset: Int, _ length: Int) -> Data? {
        guard contains(offset, length) else { return nil }
        let b = data.startIndex + offset
        return Data(data[b..<(b + length)])
    }
}

extension Data {
    mutating func appendLE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8(value >> 8))
    }

    mutating func appendLE(_ value: UInt32) {
        for shift in stride(from: 0, to: 32, by: 8) { append(UInt8((value >> UInt32(shift)) & 0xFF)) }
    }
}

// MARK: - 이미지 변환

/// ImageIO로 .ico·PNG 등을 읽어 PNG로 바꾼다
public enum GameIconImage {
    /// 캐시에 둘 아이콘의 최대 한 변 (픽셀)
    public static let maxPixelSize = 256

    /// 이미지 파일 바이트(.ico, .png, .jpg 등) → PNG. 프레임이 여럿이면(.ico) 가장 큰 것. 읽지 못하면 nil
    public static func pngData(fromImage data: Data, maxPixelSize: Int = GameIconImage.maxPixelSize) -> Data? {
        guard let image = largestImage(in: data) else { return nil }
        return pngData(from: scaled(image, maxPixelSize: maxPixelSize))
    }

    /// 프레임 중 가장 큰(넓이, 같으면 색 깊이가 큰) 이미지
    static func largestImage(in data: Data) -> CGImage? {
        guard !data.isEmpty, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var best: CGImage?
        for i in 0..<CGImageSourceGetCount(source) {
            guard let image = CGImageSourceCreateImageAtIndex(source, i, nil), image.width > 0, image.height > 0 else { continue }
            if let current = best {
                let (a, b) = (image.width * image.height, current.width * current.height)
                if a < b || (a == b && image.bitsPerPixel <= current.bitsPerPixel) { continue }
            }
            best = image
        }
        return best
    }

    /// 한 변이 maxPixelSize를 넘으면 비율을 지켜 줄인다 (키우지는 않는다)
    static func scaled(_ image: CGImage, maxPixelSize: Int) -> CGImage {
        let longest = max(image.width, image.height)
        guard maxPixelSize > 0, longest > maxPixelSize else { return image }
        let scale = Double(maxPixelSize) / Double(longest)
        let w = max(1, Int((Double(image.width) * scale).rounded())), h = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage() ?? image
    }

    static func pngData(from image: CGImage) -> Data? {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out as CFMutableData, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }
}

// MARK: - 게임 아이콘 원본 찾기

/// 게임 아이콘을 어디서 가져올지
public enum GameIconSource: Equatable, Sendable {
    /// 이미지 파일 (NW.js 게임의 package.json window.icon 등)
    case image(URL)
    /// Windows 실행 파일의 리소스
    case executable(URL)

    public var url: URL {
        switch self {
        case .image(let u), .executable(let u): return u
        }
    }

    /// 게임 프로필에서 아이콘 원본을 찾는다. 파일이 없으면 nil
    public static func resolve(for game: GameProfile, paths: Paths) -> GameIconSource? {
        guard let exe = executableURL(for: game, paths: paths) else { return nil }
        if let dir = nwjsDirectory(exe: exe, launcher: game.launcher), let icon = nwjsIcon(appDir: dir) {
            return .image(icon)
        }
        guard FileOps.exists(exe), !FileOps.isDirectory(exe) else { return nil }
        return .executable(exe)
    }

    /// profile.exe → macOS 경로. ~/... 는 홈으로, C:\... 는 보틀 prefix 안으로 바꾼다
    public static func executableURL(for game: GameProfile, paths: Paths) -> URL? {
        let raw = game.exe.trimmingCharacters(in: .whitespaces)
        if ExecutableTarget.isWindowsPath(raw) {
            let drive = String(raw.prefix(1)).lowercased()
            let rest = raw.dropFirst(2).split(whereSeparator: { $0 == "\\" || $0 == "/" }).map(String.init)
            let prefix = paths.prefixDir(game.bottle)
            // C:는 drive_c, 그 밖의 드라이브는 dosdevices/<문자>: 링크를 따른다
            var url = drive == "c"
                ? prefix.appendingPathComponent("drive_c", isDirectory: true)
                : prefix.appendingPathComponent("dosdevices/\(drive):", isDirectory: true)
            for part in rest { url.appendPathComponent(part) }
            return url
        }
        let path = HomePath.expand(raw, home: paths.userHome.path)
        guard path.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: (path as NSString).standardizingPath)
    }

    /// NW.js 게임 폴더: exe 옆에 nw.dll과 package.json이 있거나, 실행 방식이 nwjs이고 package.json이 있는 곳
    static func nwjsDirectory(exe: URL, launcher: GameLauncher) -> URL? {
        if let dir = NWJSApp.appDirectory(forExe: exe.path) { return dir }
        guard launcher == .nwjs else { return nil }
        let dir = FileOps.isDirectory(exe) ? exe : exe.deletingLastPathComponent()
        return FileOps.exists(dir.appendingPathComponent("package.json")) ? dir : nil
    }

    /// package.json의 window.icon (앱 폴더 기준), 없으면 흔한 위치 (RPG Maker MV: www/icon/icon.png, MZ: icon/icon.png)
    public static func nwjsIcon(appDir: URL) -> URL? {
        var candidates: [String] = []
        if let data = try? Data(contentsOf: appDir.appendingPathComponent("package.json")),
           let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let window = manifest["window"] as? [String: Any],
           let icon = (window["icon"] as? String)?.trimmingCharacters(in: .whitespaces), !icon.isEmpty,
           !icon.contains("://") {
            candidates.append(icon.hasPrefix("/") ? String(icon.drop(while: { $0 == "/" })) : icon)
        }
        candidates += ["www/icon/icon.png", "icon/icon.png", "icon.png"]
        let root = appDir.standardizedFileURL.path
        for relative in candidates {
            let url = appDir.appendingPathComponent(relative.replacingOccurrences(of: "\\", with: "/")).standardizedFileURL
            // ../ 로 게임 폴더 밖을 가리키면 쓰지 않는다
            guard url.path.hasPrefix(root + "/") else { continue }
            if FileOps.exists(url), !FileOps.isDirectory(url) { return url }
        }
        return nil
    }
}

// MARK: - 캐시

/// 게임 아이콘 PNG를 cache/icons/<게임 id>.png에 만들어 두고 돌려준다.
/// 원본(exe·이미지)이 바뀌었거나(수정 시각이 더 새로움) 다른 파일을 가리키면 다시 만든다.
/// 아이콘이 없는 게임도 표시 파일(<id>.source)로 기억해 매번 exe를 읽지 않는다.
/// 파일 시스템만 쓰므로 백그라운드 작업에서 불러도 된다 (메인 스레드에서는 부르지 말 것: 큰 exe를 읽는다).
public struct GameIconStore: Sendable {
    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    public var directory: URL { paths.cacheDir.appendingPathComponent("icons", isDirectory: true) }

    /// 캐시된 PNG 위치 (있는지는 보장하지 않는다)
    public func cacheFile(for id: String) -> URL { directory.appendingPathComponent("\(Self.safeName(id)).png") }

    /// 어떤 원본으로 만들었는지 적어 두는 표시 파일. 이 파일의 수정 시각이 캐시 시각이다
    func stampFile(for id: String) -> URL { directory.appendingPathComponent("\(Self.safeName(id)).source") }

    /// 게임 아이콘 PNG 파일. 원본이 없거나 아이콘을 꺼내지 못하면 nil
    public func iconPNG(for game: GameProfile) -> URL? {
        guard let source = GameIconSource.resolve(for: game, paths: paths) else { return nil }
        let png = cacheFile(for: game.id), stamp = stampFile(for: game.id)
        let key = Self.stampText(source)

        if let recorded = try? String(contentsOf: stamp, encoding: .utf8), recorded == key,
           let stampDate = Self.modificationDate(stamp), let sourceDate = Self.modificationDate(source.url),
           sourceDate <= stampDate {
            return FileOps.exists(png) ? png : nil
        }

        let data = Self.render(source)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let data {
                try data.write(to: png, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: png)
            }
            try Data(key.utf8).write(to: stamp, options: .atomic)
        } catch {
            // 캐시를 못 써도 아이콘은 보여 준다: 쓰기 실패면 다음에 다시 만든다
            return nil
        }
        return data == nil ? nil : png
    }

    /// 캐시 지우기 (게임을 지웠을 때 등)
    public func removeCache(for id: String) {
        try? FileManager.default.removeItem(at: cacheFile(for: id))
        try? FileManager.default.removeItem(at: stampFile(for: id))
    }

    static func render(_ source: GameIconSource) -> Data? {
        // 큰 exe도 통째로 읽지 않도록 메모리 매핑
        guard let data = try? Data(contentsOf: source.url, options: .alwaysMapped) else { return nil }
        switch source {
        case .image:
            return GameIconImage.pngData(fromImage: data)
        case .executable:
            guard let ico = PEIconExtractor.icoData(fromPE: data) else { return nil }
            return GameIconImage.pngData(fromImage: ico)
        }
    }

    static func stampText(_ source: GameIconSource) -> String {
        switch source {
        case .image(let u): return "image:" + u.path
        case .executable(let u): return "exe:" + u.path
        }
    }

    static func modificationDate(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// 파일 이름에 쓸 수 없는 문자를 바꾼다
    static func safeName(_ id: String) -> String {
        let cleaned = String(id.map { $0 == "/" || $0 == ":" || $0 == "\\" ? "_" : $0 })
        return cleaned.isEmpty || cleaned.hasPrefix(".") ? "_" + cleaned : cleaned
    }
}
