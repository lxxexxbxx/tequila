import Foundation

/// settings.json — 전역 설정.
public struct Settings: Codable, Equatable, Sendable {
    /// 보틀의 runtime이 null일 때 쓰는 런타임 id.
    public var defaultRuntime: String?
    /// true면 보틀/게임 설정이 바뀔 때마다 게임 폴더의 tequila-setup.json을 갱신한다.
    /// `tequila init`/`tequila export`가 켠다. 세팅 전 기기에서 옮겨 온 설정 파일을 덮어쓰지 않기 위해서다.
    public var autoExport: Bool
    /// `tequila steam login`으로 로그인한 Steam 계정 이름 (비밀번호는 steamcmd가 따로 보관한다)
    public var steamAccount: String?
    /// GUI에 애플 Game Porting Toolkit(gptk) 런타임을 보일지. 애플 라이선스가 개발·테스트용이라 기본은 숨긴다
    /// (설치된 gptk 런타임은 이 값과 상관없이 보인다)
    public var showGPTK: Bool

    public init(defaultRuntime: String? = nil, autoExport: Bool = false, steamAccount: String? = nil, showGPTK: Bool = false) {
        self.defaultRuntime = defaultRuntime
        self.autoExport = autoExport
        self.steamAccount = steamAccount
        self.showGPTK = showGPTK
    }

    enum CodingKeys: String, CodingKey { case defaultRuntime, autoExport, steamAccount, showGPTK }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultRuntime = try c.decodeIfPresent(String.self, forKey: .defaultRuntime)
        autoExport = try c.decodeIfPresent(Bool.self, forKey: .autoExport) ?? false
        steamAccount = try c.decodeIfPresent(String.self, forKey: .steamAccount)
        showGPTK = try c.decodeIfPresent(Bool.self, forKey: .showGPTK) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(defaultRuntime, forKey: .defaultRuntime)
        try c.encode(autoExport, forKey: .autoExport)
        try c.encodeIfPresent(steamAccount, forKey: .steamAccount)
        if showGPTK { try c.encode(showGPTK, forKey: .showGPTK) }
    }

    public static func load(_ paths: Paths) throws -> Settings {
        guard FileOps.exists(paths.settingsFile) else { return Settings() }
        return try JSONFile.read(Settings.self, from: paths.settingsFile)
    }

    public func save(_ paths: Paths) throws {
        try JSONFile.write(self, to: paths.settingsFile)
    }
}
