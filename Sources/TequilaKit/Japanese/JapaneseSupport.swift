import Foundation

/// 일본어 폰트 치환 (`tequila fonts <name> --jp`).
///
/// HKCU\Software\Wine\Fonts\Replacements에 MS 계열 일본어 폰트 이름 → macOS 기본 일본어 폰트를 적는다.
/// 게임은 영어 이름(MS Gothic)과 일본어 이름(ＭＳ ゴシック)을 섞어 쓰므로 둘 다 등록한다.
public enum JapaneseFonts {
    public static let registryKey = "HKEY_CURRENT_USER\\Software\\Wine\\Fonts\\Replacements"
    public static let gothic = "Hiragino Sans W3"
    public static let mincho = "Hiragino Mincho ProN W3"

    public static let replacements: [(from: String, to: String)] = [
        ("MS Gothic", gothic),
        ("MS PGothic", gothic),
        ("MS UI Gothic", gothic),
        ("MS Mincho", mincho),
        ("MS PMincho", mincho),
        ("ＭＳ ゴシック", gothic),
        ("ＭＳ Ｐゴシック", gothic),
        ("ＭＳ 明朝", mincho),
        ("ＭＳ Ｐ明朝", mincho),
        ("メイリオ", gothic),
        ("Meiryo", gothic),
        ("Meiryo UI", gothic),
    ]

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// regedit로 가져올 .reg 파일 내용. remove면 값을 지운다.
    public static func regFile(remove: Bool = false) -> String {
        var text = "Windows Registry Editor Version 5.00\r\n\r\n[\(registryKey)]\r\n"
        for (from, to) in replacements {
            text += "\"\(escape(from))\"=\(remove ? "-" : "\"\(escape(to))\"")\r\n"
        }
        return text + "\r\n"
    }

    /// regedit가 읽는 UTF-16LE(BOM 포함) 데이터.
    public static func regFileData(remove: Bool = false) -> Data {
        var data = Data([0xFF, 0xFE])
        data.append(regFile(remove: remove).data(using: .utf16LittleEndian)!)
        return data
    }

    /// macOS 경로를 Wine의 Z: 드라이브 경로로. "/" 로 시작하는 인자는 regedit가 옵션으로 읽기 때문이다.
    public static func zDrivePath(_ path: String) -> String {
        "Z:" + path.replacingOccurrences(of: "/", with: "\\")
    }
}

public final class FontManager: Sendable {
    let paths: Paths
    let runner: any ProcessRunner

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    /// 치환 값을 쓰거나 지운다. wineserver -w로 레지스트리가 디스크에 저장될 때까지 기다린다.
    public func applyJapaneseReplacements(bottle name: String, remove: Bool = false) throws {
        let manager = BottleManager(paths: paths, runner: runner)
        let config = try manager.store.load(name)
        let resolved = try manager.resolve(config)
        guard FileOps.isDirectory(resolved.prefix) else {
            throw TequilaError.environment("보틀 \(name)에 prefix가 없습니다 — `tequila reset \(name)`")
        }
        let work = try paths.makeTemporaryDirectory(prefix: "fonts")
        defer { FileOps.removeTemporary(work) }
        let reg = work.appendingPathComponent("jp-fonts.reg")
        try JapaneseFonts.regFileData(remove: remove).write(to: reg)

        let env = resolved.environment.variables
        let result = try runner.run(ProcessRequest(
            executable: resolved.wine.path, arguments: ["regedit", "/S", JapaneseFonts.zDrivePath(reg.path)], environment: env
        ))
        _ = try runner.run(ProcessRequest(executable: resolved.wineserver.path, arguments: ["-w"], environment: env))
        guard result.succeeded else {
            throw TequilaError.environment("레지스트리 가져오기 실패 (regedit 종료 코드 \(result.exitCode)): \(result.stderr.suffix(400))")
        }
        // wineserver -w가 돌아온 뒤에도 user.reg가 1초쯤 늦게 써질 때가 있다. 바뀐 내용이 보일 때까지 잠깐(최대 5초) 기다린다
        let userReg = resolved.prefix.appendingPathComponent("user.reg")
        guard FileOps.exists(userReg) else { return }
        for _ in 0..<50 {
            if ((try? currentReplacements(bottle: name)) ?? [:]).isEmpty == remove { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    /// 현재 등록된 치환 목록. prefix의 user.reg를 직접 읽는다
    /// (`wine reg query`는 일본어 로케일에서 CP932로 출력해 이름이 깨진다).
    public func currentReplacements(bottle name: String) throws -> [String: String] {
        _ = try BottleStore(paths: paths).load(name)
        let userReg = paths.prefixDir(name).appendingPathComponent("user.reg")
        guard let text = try? String(contentsOf: userReg, encoding: .utf8) else { return [:] }
        return Self.parseUserReg(text, section: "Software\\\\Wine\\\\Fonts\\\\Replacements")
    }

    /// Wine user.reg에서 한 섹션의 문자열 값들을 읽는다. 이름의 \xNNNN, \\, \" 이스케이프를 푼다.
    static func parseUserReg(_ text: String, section: String) -> [String: String] {
        var values: [String: String] = [:]
        var inSection = false
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if line.hasPrefix("[") {
                inSection = line.hasPrefix("[\(section)]")
                continue
            }
            guard inSection, line.hasPrefix("\""), let (name, rest) = readQuoted(Substring(line)),
                  rest.hasPrefix("="), let (value, _) = readQuoted(rest.dropFirst()) else { continue }
            values[name] = value
        }
        return values
    }

    /// 따옴표 문자열 하나를 읽고 나머지를 돌려준다.
    static func readQuoted(_ s: Substring) -> (String, Substring)? {
        guard s.first == "\"" else { return nil }
        var result = ""
        var i = s.index(after: s.startIndex)
        while i < s.endIndex {
            let c = s[i]
            if c == "\"" { return (result, s[s.index(after: i)...]) }
            if c == "\\" {
                let next = s.index(after: i)
                guard next < s.endIndex else { return nil }
                if s[next] == "x" {
                    var j = s.index(after: next)
                    var hex = ""
                    while j < s.endIndex, hex.count < 4, s[j].isHexDigit { hex.append(s[j]); j = s.index(after: j) }
                    if let v = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(v) { result.unicodeScalars.append(scalar) }
                    i = j
                    continue
                }
                result.append(s[next])
                i = s.index(after: next)
                continue
            }
            result.append(c)
            i = s.index(after: i)
        }
        return nil
    }
}

/// DLsite 압축 해제 (`tequila extract`). 파일명이 Shift-JIS(CP932)인 zip을 bsdtar로 푼다.
public struct ArchiveExtractor: Sendable {
    let runner: any ProcessRunner

    public init(runner: any ProcessRunner) {
        self.runner = runner
    }

    /// 대상 디렉터리를 정한다. 지정하지 않으면 게임 폴더(~/games) 아래에 확장자를 뺀 이름으로 만든다.
    public static func destination(for archive: URL, to: String?, currentDirectory: String, gamesDirectory: URL) -> URL {
        if let to {
            let expanded = (to as NSString).expandingTildeInPath
            let path = expanded.hasPrefix("/") ? expanded : (currentDirectory as NSString).appendingPathComponent(expanded)
            return URL(fileURLWithPath: (path as NSString).standardizingPath, isDirectory: true)
        }
        var name = archive.lastPathComponent
        for ext in [".tar.gz", ".tar.xz", ".tar.bz2", ".zip", ".7z", ".rar", ".tar", ".tgz", ".lzh"] where name.lowercased().hasSuffix(ext) {
            name = String(name.dropLast(ext.count))
            break
        }
        return gamesDirectory.appendingPathComponent(name, isDirectory: true)
    }

    /// bsdtar 인자. encoding이 utf-8이면 변환 옵션을 붙이지 않는다.
    public static func arguments(archive: URL, destination: URL, encoding: String) -> [String] {
        var args: [String] = []
        let enc = encoding.uppercased().replacingOccurrences(of: "-", with: "")
        if enc != "UTF8" {
            args += ["--options", "hdrcharset=\(encoding.uppercased())"]
        }
        return args + ["-xf", archive.path, "-C", destination.path]
    }

    public func extract(archive: URL, destination: URL, encoding: String = "CP932") throws {
        guard FileOps.exists(archive) else {
            throw TequilaError.user("압축 파일이 없습니다: \(archive.path)")
        }
        let fm = FileManager.default
        if FileOps.exists(destination) {
            let contents = (try? fm.contentsOfDirectory(atPath: destination.path)) ?? []
            guard FileOps.isDirectory(destination), contents.filter({ $0 != ".DS_Store" }).isEmpty else {
                throw TequilaError.user("대상 디렉터리가 이미 있고 비어 있지 않습니다: \(destination.path) — --to로 다른 위치를 지정하세요")
            }
        }
        let created = !FileOps.exists(destination)
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let result = try runner.run(ProcessRequest(
            executable: "/usr/bin/tar", arguments: Self.arguments(archive: archive, destination: destination, encoding: encoding)
        ))
        let conversionFailed = result.stderr.contains("can't be converted") || result.stderr.contains("cannot be converted")
        if !result.succeeded || conversionFailed {
            // 반쯤 풀린 폴더가 남으면 다시 풀 때 "비어 있지 않음"으로 막힌다.
            // 이 호출이 방금 만든 폴더(실패한 압축 해제 결과뿐)만 지운다. 원래 있던 폴더는 건드리지 않는다
            if created { FileOps.removeTemporary(destination) }
            if conversionFailed {
                throw TequilaError.user("압축 안 파일 이름을 \(encoding)(으)로 읽을 수 없습니다 — 다른 인코딩을 고르세요 (CLI: --encoding)")
            }
            throw TequilaError.environment("압축 해제 실패 (종료 코드 \(result.exitCode)): \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
}

extension ArchiveExtractor {
    static let archiveExtensions = [".tar.gz", ".tar.xz", ".tar.bz2", ".zip", ".7z", ".rar", ".tar", ".tgz", ".lzh"]

    /// 풀 수 있는 압축 파일인지 (확장자로)
    public static func isArchive(_ url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return archiveExtensions.contains { name.hasSuffix($0) }
    }

    /// 게임 폴더 아래 기본 위치. 이미 있고 비어 있지 않으면 `이름 2`, `이름 3`…
    public static func availableDestination(for archive: URL, gamesDirectory: URL) -> URL {
        let base = destination(for: archive, to: nil, currentDirectory: "/", gamesDirectory: gamesDirectory)
        var candidate = base
        var n = 2
        while FileOps.exists(candidate) {
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: candidate.path)) ?? []
            if FileOps.isDirectory(candidate), contents.allSatisfy({ $0 == ".DS_Store" }) { break }
            candidate = base.deletingLastPathComponent().appendingPathComponent("\(base.lastPathComponent) \(n)", isDirectory: true)
            n += 1
        }
        return candidate
    }

    /// 푼 폴더에서 게임 제목으로 쓸 이름: 폴더가 하나만 있으면 그 이름, 아니면 푼 폴더 이름 (NFC로)
    public static func suggestedTitle(in destination: URL) -> String {
        let items = ((try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? [])
            .filter { !$0.hasPrefix(".") && $0 != "__MACOSX" }
        let name: String
        if items.count == 1, FileOps.isDirectory(destination.appendingPathComponent(items[0])) {
            name = items[0]
        } else {
            name = destination.lastPathComponent
        }
        return name.precomposedStringWithCanonicalMapping
    }
}
