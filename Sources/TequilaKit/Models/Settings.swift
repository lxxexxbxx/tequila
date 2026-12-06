import Foundation

/// settings.json — 전역 설정.
public struct Settings: Codable, Equatable, Sendable {
    /// 보틀의 runtime이 null일 때 쓰는 런타임 id.
    public var defaultRuntime: String?
    /// true면 보틀/게임 설정이 바뀔 때마다 게임 폴더의 tequila-setup.json을 갱신한다.
    /// `tequila init`/`tequila export`가 켠다. 세팅 전 기기에서 옮겨 온 설정 파일을 덮어쓰지 않기 위해서다.
    public var autoExport: Bool

    public init(defaultRuntime: String? = nil, autoExport: Bool = false) {
        self.defaultRuntime = defaultRuntime
        self.autoExport = autoExport
    }

    enum CodingKeys: String, CodingKey { case defaultRuntime, autoExport }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultRuntime = try c.decodeIfPresent(String.self, forKey: .defaultRuntime)
        autoExport = try c.decodeIfPresent(Bool.self, forKey: .autoExport) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(defaultRuntime, forKey: .defaultRuntime)
        try c.encode(autoExport, forKey: .autoExport)
    }

    public static func load(_ paths: Paths) throws -> Settings {
        guard FileOps.exists(paths.settingsFile) else { return Settings() }
        return try JSONFile.read(Settings.self, from: paths.settingsFile)
    }

    public func save(_ paths: Paths) throws {
        try JSONFile.write(self, to: paths.settingsFile)
    }
}
