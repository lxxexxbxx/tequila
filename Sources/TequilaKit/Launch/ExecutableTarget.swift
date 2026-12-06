import Foundation

/// `tequila run`의 <exe> 인자를 해석한 결과.
public struct ExecutableTarget: Sendable, Equatable {
    public enum Location: Sendable, Equatable {
        /// macOS 절대 경로
        case mac(String)
        /// C:\ 처럼 드라이브 문자로 시작하는 Windows 경로 (그대로 Wine에 넘긴다)
        case windows(String)
    }

    public enum Kind: Sendable, Equatable {
        /// .exe 등 — `wine <path>`
        case program
        /// .msi — `wine msiexec /i <path>`
        case installer
        /// .bat/.cmd — `wine cmd /c <path>`
        case batch
    }

    public var location: Location
    public var kind: Kind

    public var path: String {
        switch location {
        case .mac(let p), .windows(let p): return p
        }
    }

    /// 마지막 경로 요소 (Windows 경로는 \ 기준)
    public var fileName: String {
        let separators: Set<Character> = location.isWindows ? ["\\", "/"] : ["/"]
        return path.split(whereSeparator: { separators.contains($0) }).last.map(String.init) ?? path
    }

    /// 확장자를 뺀 이름. 로그 파일 이름에 쓴다.
    public var baseName: String {
        let name = fileName
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        return String(name[..<dot])
    }

    public static func isWindowsPath(_ text: String) -> Bool {
        let chars = Array(text)
        guard chars.count >= 3 else { return false }
        return chars[0].isASCII && chars[0].isLetter && chars[1] == ":" && (chars[2] == "\\" || chars[2] == "/")
    }

    static func kind(forFileName name: String) -> Kind {
        let lower = name.lowercased()
        if lower.hasSuffix(".msi") { return .installer }
        if lower.hasSuffix(".bat") || lower.hasSuffix(".cmd") { return .batch }
        return .program
    }

    /// 입력 문자열을 분류한다. macOS 경로는 절대 경로로 바꾸고, 파일이 없으면 사용자 오류.
    public static func classify(
        _ input: String,
        currentDirectory: String,
        homeDirectory: String = NSHomeDirectory(),
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) throws -> ExecutableTarget {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { throw TequilaError.user("실행 파일 경로가 비어 있습니다") }

        if isWindowsPath(trimmed) {
            let target = ExecutableTarget(location: .windows(trimmed), kind: .program)
            return ExecutableTarget(location: target.location, kind: kind(forFileName: target.fileName))
        }

        var path = HomePath.expand(trimmed, home: homeDirectory)
        if !path.hasPrefix("/") {
            path = (currentDirectory as NSString).appendingPathComponent(path)
        }
        path = (path as NSString).standardizingPath
        guard fileExists(path) else {
            throw TequilaError.user("파일이 없습니다: \(path)")
        }
        return ExecutableTarget(location: .mac(path), kind: kind(forFileName: (path as NSString).lastPathComponent))
    }

    /// wine 뒤에 붙일 인자.
    public func wineArguments(extra: [String] = []) -> [String] {
        switch kind {
        case .program: return [path] + extra
        case .installer: return ["msiexec", "/i", path] + extra
        case .batch: return ["cmd", "/c", path] + extra
        }
    }

    /// macOS 경로일 때 작업 디렉터리 (exe가 있는 디렉터리).
    public var macDirectory: String? {
        guard case .mac(let p) = location else { return nil }
        return (p as NSString).deletingLastPathComponent
    }

    /// Windows 경로일 때 디렉터리 부분. "C:\foo\a.exe" → "C:\foo", "C:\a.exe" → "C:\"
    public var windowsDirectory: String? {
        guard case .windows(let p) = location else { return nil }
        guard let idx = p.lastIndex(where: { $0 == "\\" || $0 == "/" }) else { return nil }
        let dir = String(p[..<idx])
        return dir.count == 2 ? dir + "\\" : dir
    }
}

extension ExecutableTarget.Location {
    var isWindows: Bool {
        if case .windows = self { return true }
        return false
    }
}
