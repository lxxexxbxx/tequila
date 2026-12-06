import Foundation

/// Wine 빌드 종류.
public enum WineFlavor: String, Codable, CaseIterable, Sendable {
    case staging
    case devel
    case stable
}

/// runtime.json — 설치된 런타임 하나의 정보. 경로는 런타임 디렉터리 기준 상대 경로.
public struct RuntimeInfo: Codable, Equatable, Sendable {
    public var id: String
    /// 런타임 종류. 지금은 "gcenx-winehq"만 지원한다.
    public var source: String
    public var flavor: WineFlavor
    public var version: String
    public var assetURL: String
    public var sha256: String
    public var bundlePath: String
    public var wineBinary: String
    public var wineserverBinary: String
    public var wineVersionString: String
    public var installedAt: Date

    public init(
        id: String,
        source: String,
        flavor: WineFlavor,
        version: String,
        assetURL: String,
        sha256: String,
        bundlePath: String,
        wineBinary: String,
        wineserverBinary: String,
        wineVersionString: String,
        installedAt: Date
    ) {
        self.id = id
        self.source = source
        self.flavor = flavor
        self.version = version
        self.assetURL = assetURL
        self.sha256 = sha256
        self.bundlePath = bundlePath
        self.wineBinary = wineBinary
        self.wineserverBinary = wineserverBinary
        self.wineVersionString = wineVersionString
        self.installedAt = installedAt
    }

    public static func makeID(flavor: WineFlavor, version: String) -> String {
        "\(flavor.rawValue)-\(version)"
    }
}
