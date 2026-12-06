import CryptoKit
import Darwin
import Foundation

/// 파일 관련 공통 작업.
public enum FileOps {
    /// 휴지통으로 보낸다. 이 도구는 영구 삭제를 하지 않는다.
    @discardableResult
    public static func trash(_ url: URL) throws -> URL? {
        var resulting: NSURL?
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
        } catch {
            throw TequilaError.environment("휴지통으로 옮기지 못했습니다: \(url.path) (\(error.localizedDescription))")
        }
        return resulting as URL?
    }

    /// 임시 디렉터리와 이 도구가 만든 로그만 영구 삭제한다.
    public static func removeTemporary(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    /// 파일의 sha256 (소문자 16진수).
    public static func sha256(of url: URL) throws -> String {
        guard let handle = FileHandle(forReadingAtPath: url.path) else {
            throw TequilaError.environment("파일을 열 수 없습니다: \(url.path)")
        }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 4 * 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// src 아래 파일을 dst 아래 같은 위치로 복사한다. 이미 있는 파일은 건너뛴다.
    /// replaceOlder면 src 쪽이 더 새로운 파일은 dst 쪽을 휴지통으로 보내고 바꾼다.
    /// 심볼릭 링크는 따라가지 않고 건너뛴다.
    public static func mergeCopy(
        from src: URL, into dst: URL, replaceOlder: Bool = false,
        trash: (URL) throws -> Void = { _ = try FileOps.trash($0) }
    ) throws -> (copied: Int, skipped: Int, replaced: Int) {
        let fm = FileManager.default
        var copied = 0, skipped = 0, replaced = 0
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]
        guard let enumerator = fm.enumerator(at: src, includingPropertiesForKeys: keys, options: []) else {
            throw TequilaError.environment("폴더를 읽을 수 없습니다: \(src.path)")
        }
        let base = src.standardizedFileURL.path
        for case let url as URL in enumerator {
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(base + "/") else { continue }
            let target = dst.appendingPathComponent(String(path.dropFirst(base.count + 1)))
            let values = try url.resourceValues(forKeys: Set(keys))
            if values.isSymbolicLink == true { continue }
            if values.isDirectory == true {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                continue
            }
            if fm.fileExists(atPath: target.path) {
                let existing = (try? target.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                if replaceOlder, let mine = values.contentModificationDate, let theirs = existing, mine > theirs.addingTimeInterval(2) {
                    try trash(target)
                    try fm.copyItem(at: url, to: target)
                    replaced += 1
                } else {
                    skipped += 1
                }
                continue
            }
            try fm.copyItem(at: url, to: target)
            copied += 1
        }
        return (copied, skipped, replaced)
    }

    /// 파일 하나를 mergeCopy와 같은 규칙으로 복사한다.
    public static func mergeCopyFile(
        from src: URL, to dst: URL, replaceOlder: Bool = false,
        trash: (URL) throws -> Void = { _ = try FileOps.trash($0) }
    ) throws -> (copied: Int, skipped: Int, replaced: Int) {
        let fm = FileManager.default
        try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard fm.fileExists(atPath: dst.path) else {
            try fm.copyItem(at: src, to: dst)
            return (1, 0, 0)
        }
        let mine = (try? src.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let theirs = (try? dst.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if replaceOlder, let mine, let theirs, mine > theirs.addingTimeInterval(2) {
            try trash(dst)
            try fm.copyItem(at: src, to: dst)
            return (0, 0, 1)
        }
        return (0, 1, 0)
    }

    public static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    public static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    public static func fileSize(_ url: URL) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        return (attrs[.size] as? NSNumber)?.int64Value
    }

    /// 디렉터리가 실제로 차지하는 디스크 용량. 심볼릭 링크는 따라가지 않는다.
    public static func allocatedSize(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isSymbolicLinkKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else {
            return 0
        }
        var total: Int64 = 0
        for case let item as URL in enumerator {
            guard let values = try? item.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isSymbolicLink == true { continue }
            if values.isRegularFile == true {
                total += Int64(values.totalFileAllocatedSize ?? 0)
            }
        }
        return total
    }

    /// 사람이 읽기 좋은 크기 표기.
    public static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: bytes)
    }

    /// 파일에 확장 속성이 있는지.
    public static func hasExtendedAttribute(_ name: String, at path: String) -> Bool {
        getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }

    /// 디렉터리 아래(자신 포함) 확장 속성이 남아 있는 항목 수.
    public static func countItems(withExtendedAttribute name: String, under url: URL) -> Int {
        var count = hasExtendedAttribute(name, at: url.path) ? 1 : 0
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [], errorHandler: { _, _ in true }) else {
            return count
        }
        for case let item as URL in enumerator where hasExtendedAttribute(name, at: item.path) {
            count += 1
        }
        return count
    }

    /// 볼륨 여유 공간. 경로가 아직 없으면 존재하는 가장 가까운 상위 디렉터리로 계산한다.
    public static func availableCapacity(near url: URL) -> Int64? {
        var probe = url
        while !FileManager.default.fileExists(atPath: probe.path) && probe.path != "/" {
            probe = probe.deletingLastPathComponent()
        }
        let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let important = values?.volumeAvailableCapacityForImportantUsage, important > 0 {
            return important
        }
        return values?.volumeAvailableCapacity.map(Int64.init)
    }
}
