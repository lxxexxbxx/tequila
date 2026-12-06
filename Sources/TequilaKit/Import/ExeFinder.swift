import Foundation

/// 게임 폴더에서 실행할 exe를 고른다. 크래시 핸들러, 설치·재배포 프로그램 등은 뺀다.
public enum ExeFinder {
    public struct Candidate: Equatable, Sendable {
        /// 게임 폴더 기준 경로 (/ 구분)
        public var relativePath: String
        public var score: Int
    }

    static let excludedPrefixes = [
        "unitycrashhandler", "unins", "vcredist", "vc_redist", "dxsetup", "dotnetfx", "ndp4", "oalinst", "physx",
        "ue4prereqsetup", "ueprereqsetup", "crashpad_handler", "crashreportclient", "notification_helper",
        "python", "zsync", "nwjc", "7z", "setup_", "installer",
    ]
    static let excludedDirectories: Set<String> = [
        "_commonredist", "redist", "redistributables", "__installer", "directx", "vcredist", "dotnet",
        "installers", "prerequisites", "engine", "lib",
    ]
    static let penalizedWords = ["config", "setup", "launcher", "setting", "editor", "tool", "updater", "patch", "server", "benchmark"]
    static let maxDepth = 5

    /// 점수가 높은 순. 경로가 얕을수록, Unity(<이름>_Data가 옆에 있음)·RPG Maker/울프(Game.exe)·폴더 이름과 같은 exe일수록 높다.
    public static func candidates(in dir: URL, title: String? = nil) -> [Candidate] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        let base = dir.standardizedFileURL.path
        let names = [dir.lastPathComponent, title].compactMap { $0 }.map(normalize).filter { !$0.isEmpty }
        var result: [Candidate] = []
        for case let url as URL in enumerator {
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(base + "/") else { continue }
            let relative = String(path.dropFirst(base.count + 1))
            let parts = relative.split(separator: "/")
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values?.isDirectory == true {
                if parts.count >= maxDepth || excludedDirectories.contains(url.lastPathComponent.lowercased()) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard url.pathExtension.lowercased() == "exe", values?.isSymbolicLink != true else { continue }
            let stem = url.deletingPathExtension().lastPathComponent
            let lower = stem.lowercased()
            if excludedPrefixes.contains(where: { lower.hasPrefix($0) }) { continue }

            var score = 100 - (parts.count - 1) * 15
            let sibling = url.deletingLastPathComponent().appendingPathComponent("\(stem)_Data", isDirectory: true)
            if FileOps.isDirectory(sibling) { score += 50 }
            if lower == "game" || lower == "gamepro" { score += 30 }
            if names.contains(normalize(stem)) { score += 40 }
            if penalizedWords.contains(where: { lower.contains($0) }) { score -= 40 }
            if lower.hasSuffix("-win64-shipping") || lower.hasSuffix("-win32-shipping") { score -= 10 }
            result.append(Candidate(relativePath: relative, score: score))
        }
        return result.sorted { $0.score != $1.score ? $0.score > $1.score : $0.relativePath < $1.relativePath }
    }

    /// 1, 2위 점수가 가까우면 사람이 골라야 한다.
    public static func isAmbiguous(_ candidates: [Candidate]) -> Bool {
        candidates.count > 1 && candidates[0].score - candidates[1].score < 20
    }

    static func normalize(_ s: String) -> String {
        String(String.UnicodeScalarView(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }))
    }
}
