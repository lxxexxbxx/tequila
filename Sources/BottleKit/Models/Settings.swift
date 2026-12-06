import Foundation

/// settings.json — 전역 설정.
public struct Settings: Codable, Equatable, Sendable {
    /// 보틀의 runtime이 null일 때 쓰는 런타임 id.
    public var defaultRuntime: String?

    public init(defaultRuntime: String? = nil) {
        self.defaultRuntime = defaultRuntime
    }

    enum CodingKeys: String, CodingKey { case defaultRuntime }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultRuntime = try c.decodeIfPresent(String.self, forKey: .defaultRuntime)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(defaultRuntime, forKey: .defaultRuntime)
    }

    public static func load(_ paths: Paths) throws -> Settings {
        guard FileOps.exists(paths.settingsFile) else { return Settings() }
        return try JSONFile.read(Settings.self, from: paths.settingsFile)
    }

    public func save(_ paths: Paths) throws {
        try JSONFile.write(self, to: paths.settingsFile)
    }
}
