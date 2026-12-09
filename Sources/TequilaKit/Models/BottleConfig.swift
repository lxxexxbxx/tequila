import Foundation

public enum Renderer: String, Codable, CaseIterable, Sendable {
    /// Wine 내장 Direct3D (DX9 이하, 2D 게임)
    case wined3d
    /// DXVK-macOS (DX10/11)
    case dxvk
    /// 애플 D3DMetal (DX11/12 → Metal). gptk 런타임에서만 쓸 수 있다
    case d3dmetal

    /// 이 런타임에서 쓸 수 있는 렌더러인지. d3dmetal은 gptk 런타임, 나머지는 어디서나
    public func isSupported(by flavor: WineFlavor) -> Bool {
        self != .d3dmetal || flavor.hasD3DMetal
    }

    /// 런타임을 새로 고를 때 기본 렌더러
    public static func preferred(for flavor: WineFlavor) -> Renderer {
        flavor.hasD3DMetal ? .d3dmetal : .wined3d
    }
}

/// bottle.json — 보틀 설정. WINEPREFIX(prefix/)와 분리해 둔다.
public struct BottleConfig: Codable, Equatable, Sendable {
    public var name: String
    /// 런타임 id. nil이면 settings.json의 기본 런타임.
    public var runtime: String?
    public var renderer: Renderer
    /// LANG, LC_ALL에 넣을 값. nil이면 상속값 유지.
    public var locale: String?
    public var env: [String: String]
    /// DLL 이름 → 모드 ("n,b", "b", "" 등)
    public var dllOverrides: [String: String]
    /// DXVK 전환 때 복사한 DLL 이름 (확장자 없음). Phase 4.
    public var rendererDlls: [String]?
    /// 복사한 DXVK 버전. Phase 4.
    public var dxvkVersion: String?
    /// DXVK 2.x 이후가 쓰는 Vulkan 드라이버 KosmicKrisp의 버전 (dxvk 렌더러일 때 `VK_DRIVER_FILES`로 연결)
    public var kosmicKrispVersion: String?
    /// OpenGL을 Mesa(zink → Vulkan)로 돌릴 때 그 Mesa 버전. nil이면 Wine의 OpenGL (macOS의 낡은 2.1 컨텍스트)
    public var mesaVersion: String?
    public var createdAt: Date

    public init(
        name: String,
        runtime: String? = nil,
        renderer: Renderer = .wined3d,
        locale: String? = nil,
        env: [String: String] = [:],
        dllOverrides: [String: String] = [:],
        rendererDlls: [String]? = nil,
        dxvkVersion: String? = nil,
        kosmicKrispVersion: String? = nil,
        mesaVersion: String? = nil,
        createdAt: Date = Date()
    ) {
        self.name = name
        self.runtime = runtime
        self.renderer = renderer
        self.locale = locale
        self.env = env
        self.dllOverrides = dllOverrides
        self.rendererDlls = rendererDlls
        self.dxvkVersion = dxvkVersion
        self.kosmicKrispVersion = kosmicKrispVersion
        self.mesaVersion = mesaVersion
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case name, runtime, renderer, locale, env, dllOverrides, rendererDlls, dxvkVersion, kosmicKrispVersion, mesaVersion, createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        runtime = try c.decodeIfPresent(String.self, forKey: .runtime)
        renderer = try c.decodeIfPresent(Renderer.self, forKey: .renderer) ?? .wined3d
        locale = try c.decodeIfPresent(String.self, forKey: .locale)
        env = try c.decodeIfPresent([String: String].self, forKey: .env) ?? [:]
        dllOverrides = try c.decodeIfPresent([String: String].self, forKey: .dllOverrides) ?? [:]
        rendererDlls = try c.decodeIfPresent([String].self, forKey: .rendererDlls)
        dxvkVersion = try c.decodeIfPresent(String.self, forKey: .dxvkVersion)
        kosmicKrispVersion = try c.decodeIfPresent(String.self, forKey: .kosmicKrispVersion)
        mesaVersion = try c.decodeIfPresent(String.self, forKey: .mesaVersion)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(timeIntervalSince1970: 0)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(runtime, forKey: .runtime) // null을 명시적으로 쓴다
        try c.encode(renderer, forKey: .renderer)
        try c.encode(locale, forKey: .locale)
        try c.encode(env, forKey: .env)
        try c.encode(dllOverrides, forKey: .dllOverrides)
        try c.encodeIfPresent(rendererDlls, forKey: .rendererDlls)
        try c.encodeIfPresent(dxvkVersion, forKey: .dxvkVersion)
        try c.encodeIfPresent(kosmicKrispVersion, forKey: .kosmicKrispVersion)
        try c.encodeIfPresent(mesaVersion, forKey: .mesaVersion)
        try c.encode(createdAt, forKey: .createdAt)
    }
}
