import Foundation

/// games.json의 항목 하나.
public struct GameProfile: Codable, Equatable, Sendable {
    public var id: String
    public var title: String?
    public var bottle: String
    /// macOS 절대 경로 또는 C:\ 로 시작하는 Windows 경로
    public var exe: String
    public var args: [String]
    public var env: [String: String]
    public var dllOverrides: [String: String]
    public var lastPlayedAt: Date?

    public init(
        id: String,
        title: String? = nil,
        bottle: String,
        exe: String,
        args: [String] = [],
        env: [String: String] = [:],
        dllOverrides: [String: String] = [:],
        lastPlayedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.bottle = bottle
        self.exe = exe
        self.args = args
        self.env = env
        self.dllOverrides = dllOverrides
        self.lastPlayedAt = lastPlayedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, bottle, exe, args, env, dllOverrides, lastPlayedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        bottle = try c.decode(String.self, forKey: .bottle)
        exe = try c.decode(String.self, forKey: .exe)
        args = try c.decodeIfPresent([String].self, forKey: .args) ?? []
        env = try c.decodeIfPresent([String: String].self, forKey: .env) ?? [:]
        dllOverrides = try c.decodeIfPresent([String: String].self, forKey: .dllOverrides) ?? [:]
        lastPlayedAt = try c.decodeIfPresent(Date.self, forKey: .lastPlayedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(bottle, forKey: .bottle)
        try c.encode(exe, forKey: .exe)
        try c.encode(args, forKey: .args)
        try c.encode(env, forKey: .env)
        try c.encode(dllOverrides, forKey: .dllOverrides)
        try c.encode(lastPlayedAt, forKey: .lastPlayedAt)
    }

    public var displayTitle: String { title ?? id }
}
