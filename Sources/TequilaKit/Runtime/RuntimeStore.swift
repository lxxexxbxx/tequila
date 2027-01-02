import Foundation

/// 설치된 런타임 조회와 기본 런타임 관리. 네트워크를 쓰지 않음
public struct RuntimeStore: Sendable {
    public static let supportedSource = "gcenx-winehq"
    public static let gptkSource = "gcenx-gptk"
    public static let supportedSources: Set<String> = [supportedSource, gptkSource]

    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    /// 설치된 런타임 목록 (id 순). runtime.json이 깨진 디렉터리는 건너뜀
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

    /// id로 런타임을 읽음. 없으면 환경 오류(2).
    public func runtime(_ id: String) throws -> RuntimeInfo {
        guard isInstalled(id) else {
            throw TequilaError.environment(L("런타임 없음: \(id), `tequila runtime list`로 설치된 런타임을 확인하세요"))
        }
        let info = try JSONFile.read(RuntimeInfo.self, from: paths.runtimeInfoFile(id))
        guard Self.supportedSources.contains(info.source) else {
            throw TequilaError.environment(L("지원하지 않는 런타임: \(id) (source=\(info.source))"))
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

    /// 보틀 설정의 runtime 값(nil이면 기본값)을 실제 런타임으로 바꿈
    public func resolve(_ id: String?) throws -> RuntimeInfo {
        if let id { return try runtime(id) }
        guard let def = defaultRuntimeID() else {
            throw TequilaError.environment(L("런타임 없음: 기본 런타임이 지정되지 않았습니다. `tequila runtime install`로 설치하세요"))
        }
        return try runtime(def)
    }

    /// 보틀의 런타임을 newID(nil이면 기본 런타임)로 바꿔도 되는지 확인함
    /// gptk(Wine 7.7)와 WineHQ(11.x)는 prefix 형식이 달라 초기화된 prefix를 그대로 넘길 수 없고,
    /// d3dmetal 렌더러는 gptk 런타임에서만 됨
    public func checkRuntimeChange(_ config: BottleConfig, to newID: String?) throws {
        let next = try resolve(newID)
        guard config.renderer.isSupported(by: next.flavor) else {
            throw TequilaError.user(L("렌더러가 d3dmetal이라 \(next.id)로 바꿀 수 없습니다. 먼저 렌더러를 wined3d나 dxvk로 바꾸세요"))
        }
        guard let current = try? resolve(config.runtime) else { return }
        let initialized = FileOps.isDirectory(paths.prefixDir(config.name).appendingPathComponent("drive_c/windows/system32"))
        if initialized, current.flavor.hasD3DMetal != next.flavor.hasD3DMetal {
            throw TequilaError.user(L("\(current.id)와 \(next.id)는 prefix 형식이 달라 바꿀 수 없습니다 (GPTK는 Wine 7.7 기반). 새 보틀을 만드세요"))
        }
    }

    // MARK: 경로

    public func directory(of info: RuntimeInfo) -> URL { paths.runtimeDir(info.id) }
    public func wineURL(_ info: RuntimeInfo) -> URL { directory(of: info).appendingPathComponent(info.wineBinary) }
    public func wineserverURL(_ info: RuntimeInfo) -> URL { directory(of: info).appendingPathComponent(info.wineserverBinary) }
    public func bundleURL(_ info: RuntimeInfo) -> URL { directory(of: info).appendingPathComponent(info.bundlePath, isDirectory: true) }
    public func binDirectory(_ info: RuntimeInfo) -> URL { wineURL(info).deletingLastPathComponent() }
}
