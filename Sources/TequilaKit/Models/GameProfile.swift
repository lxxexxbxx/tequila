import Foundation

/// 게임을 무엇으로 실행할지
public enum GameLauncher: String, Codable, Sendable, CaseIterable {
    /// 보틀의 Wine으로 exe 실행
    case wine
    /// 맥용 NW.js로 게임 폴더(package.json) 실행. Wine을 거치지 않는다 (RPG Maker MV/MZ 등)
    case nwjs
}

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
    public var launcher: GameLauncher
    public var lastPlayedAt: Date?

    public init(
        id: String,
        title: String? = nil,
        bottle: String,
        exe: String,
        args: [String] = [],
        env: [String: String] = [:],
        dllOverrides: [String: String] = [:],
        launcher: GameLauncher = .wine,
        lastPlayedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.bottle = bottle
        self.exe = exe
        self.args = args
        self.env = env
        self.dllOverrides = dllOverrides
        self.launcher = launcher
        self.lastPlayedAt = lastPlayedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, bottle, exe, args, env, dllOverrides, launcher, lastPlayedAt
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
        launcher = try c.decodeIfPresent(GameLauncher.self, forKey: .launcher) ?? .wine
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
        try c.encode(launcher, forKey: .launcher)
        try c.encode(lastPlayedAt, forKey: .lastPlayedAt)
    }

    public var displayTitle: String { title ?? id }
}

extension GameProfile {
    /// 인자가 들어 있는가 (대소문자 무시)
    public func hasArgument(_ argument: String) -> Bool {
        args.contains { $0.caseInsensitiveCompare(argument) == .orderedSame }
    }

    /// 인자를 한 번만 넣거나 모두 뺀 프로필
    public func settingArgument(_ argument: String, _ on: Bool) -> GameProfile {
        var profile = self
        profile.args.removeAll { $0.caseInsensitiveCompare(argument) == .orderedSame }
        if on { profile.args.append(argument) }
        return profile
    }
}
