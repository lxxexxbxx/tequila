import Foundation

/// /usr/bin/tar(bsdtar)로 압축을 푼다.
public struct Extractor: Sendable {
    let runner: any ProcessRunner

    public init(runner: any ProcessRunner) {
        self.runner = runner
    }

    public func extract(_ archive: URL, into directory: URL, extraOptions: [String] = []) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let result = try runner.run(ProcessRequest(
            executable: "/usr/bin/tar",
            arguments: extraOptions + ["-xf", archive.path, "-C", directory.path]
        ))
        guard result.succeeded else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw TequilaError.environment("압축 해제 실패: \(archive.lastPathComponent)\(detail.isEmpty ? "" : " — \(detail)")")
        }
    }

    /// 디렉터리 아래에서 확장자가 ext인 항목을 찾는다 (번들 내부로는 들어가지 않는다).
    public static func findItems(withExtension ext: String, in directory: URL, maxDepth: Int) -> [URL] {
        var found: [URL] = []
        func walk(_ dir: URL, depth: Int) {
            guard depth <= maxDepth,
                  let entries = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            else { return }
            for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if values?.isSymbolicLink == true { continue }
                if entry.pathExtension.lowercased() == ext.lowercased() {
                    found.append(entry)
                } else if values?.isDirectory == true {
                    walk(entry, depth: depth + 1)
                }
            }
        }
        walk(directory, depth: 1)
        return found
    }
}

/// 번들 안에서 wine, wineserver 바이너리를 찾는다. 경로를 하드코딩하지 않는다.
///
/// 탐색 순서:
/// 1. <번들>/Contents/Resources/wine/bin/wine
/// 2. <번들>/Contents/Resources/wine/bin/wine64
/// 3. 번들 아래 bin/wine* 재귀 탐색 (깊이 4)
/// wineserver는 찾은 wine과 같은 디렉터리에서 찾는다.
public enum WineBinaryLocator {
    public struct Result: Equatable, Sendable {
        public var wine: URL
        public var wineserver: URL
    }

    public static func locate(in bundle: URL) -> Result? {
        let fm = FileManager.default
        let fixed = [
            bundle.appendingPathComponent("Contents/Resources/wine/bin/wine"),
            bundle.appendingPathComponent("Contents/Resources/wine/bin/wine64"),
        ]
        for candidate in fixed where fm.isExecutableFile(atPath: candidate.path) {
            if let server = wineserver(besides: candidate) {
                return Result(wine: candidate, wineserver: server)
            }
        }
        for binDir in binDirectories(under: bundle, maxDepth: 4) {
            for name in ["wine", "wine64"] {
                let candidate = binDir.appendingPathComponent(name)
                if fm.isExecutableFile(atPath: candidate.path), let server = wineserver(besides: candidate) {
                    return Result(wine: candidate, wineserver: server)
                }
            }
            let others = ((try? fm.contentsOfDirectory(atPath: binDir.path)) ?? [])
                .filter { $0.hasPrefix("wine") && $0 != "wineserver" }
                .sorted()
            for name in others {
                let candidate = binDir.appendingPathComponent(name)
                if fm.isExecutableFile(atPath: candidate.path), let server = wineserver(besides: candidate) {
                    return Result(wine: candidate, wineserver: server)
                }
            }
        }
        return nil
    }

    private static func wineserver(besides wine: URL) -> URL? {
        let server = wine.deletingLastPathComponent().appendingPathComponent("wineserver")
        return FileManager.default.isExecutableFile(atPath: server.path) ? server : nil
    }

    private static func binDirectories(under root: URL, maxDepth: Int) -> [URL] {
        var result: [URL] = []
        func walk(_ dir: URL, depth: Int) {
            guard depth <= maxDepth,
                  let entries = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            else { return }
            for entry in entries.sorted(by: { $0.path < $1.path }) {
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
                if entry.lastPathComponent == "bin" { result.append(entry) }
                walk(entry, depth: depth + 1)
            }
        }
        walk(root, depth: 1)
        return result
    }

    /// URL을 base 기준 상대 경로로.
    public static func relativePath(_ url: URL, to base: URL) -> String {
        let b = base.standardizedFileURL.path
        let p = url.standardizedFileURL.path
        guard p.hasPrefix(b + "/") else { return p }
        return String(p.dropFirst(b.count + 1))
    }
}
