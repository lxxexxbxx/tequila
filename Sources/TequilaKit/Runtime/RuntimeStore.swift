import Foundation

/// 설치된 런타임 조회와 기본 런타임 관리. 네트워크를 쓰지 않는다.
public struct RuntimeStore: Sendable {
    public static let supportedSource = "gcenx-winehq"

    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    /// 설치된 런타임 목록 (id 순). runtime.json이 깨진 디렉터리는 건너뛴다.
    public func installed() -> [RuntimeInfo] {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: paths.runtimesDir, includingPropertiesForKeys: nil) else {
            return []
        }
        return entries
            .filter { FileOps.exists($0.appendingPathComponent("runtime.json")) }
            .compactMap { try? JSONFile.read(RuntimeInfo.self, from: $0.appendingPathComponent("runtime.json")) }
            .sorted { VersionOrder.compare($0.version, $1.version) > 0 || ($0.version == $1.version && $0.id < $1.id) }
    }

    public func isInstalled(_ id: String) -> Bool {
        FileOps.exists(paths.runtimeInfoFile(id))
    }

    /// id로 런타임을 읽는다. 없으면 환경 오류(2).
    public func runtime(_ id: String) throws -> RuntimeInfo {
        guard isInstalled(id) else {
            throw TequilaError.environment("런타임 없음: \(id) — `tequila runtime list`로 설치된 런타임을 확인하세요")
        }
        let info = try JSONFile.read(RuntimeInfo.self, from: paths.runtimeInfoFile(id))
        guard info.source == Self.supportedSource else {
            throw TequilaError.environment("지원하지 않는 런타임: \(id) (source=\(info.source))")
        }
        return info
    }

    public func defaultRuntimeID() -> String? {
        (try? Settings.load(paths))?.defaultRuntime
    }

    public func setDefault(_ id: String?) throws {
        if let id { _ = try runtime(id) }
        var settings = try Settings.load(paths)
        settings.defaultRuntime = id
        try settings.save(paths)
    }

    /// 보틀 설정의 runtime 값(nil이면 기본값)을 실제 런타임으로 바꾼다.
    public func resolve(_ id: String?) throws -> RuntimeInfo {
        if let id { return try runtime(id) }
        guard let def = defaultRuntimeID() else {
            throw TequilaError.environment("런타임 없음: 기본 런타임이 지정되지 않았습니다 — `tequila runtime install`로 설치하세요")
        }
        return try runtime(def)
    }

    // MARK: 경로

    public func directory(of info: RuntimeInfo) -> URL { paths.runtimeDir(info.id) }
    public func wineURL(_ info: RuntimeInfo) -> URL { directory(of: info).appendingPathComponent(info.wineBinary) }
    public func wineserverURL(_ info: RuntimeInfo) -> URL { directory(of: info).appendingPathComponent(info.wineserverBinary) }
    public func bundleURL(_ info: RuntimeInfo) -> URL { directory(of: info).appendingPathComponent(info.bundlePath, isDirectory: true) }
    public func binDirectory(_ info: RuntimeInfo) -> URL { wineURL(info).deletingLastPathComponent() }
}
