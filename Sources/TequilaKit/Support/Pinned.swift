import Foundation

/// 이 tequila로 검증한 판.
///
/// 버전을 고르지 않으면 GitHub 최신 대신 이 판을 받는다. 그래서 새 기기마다 다른 판이 깔리지 않는다.
/// 받은 파일은 GitHub API의 digest가 없어도 아래 sha256과 대조한다. 값은 Mac mini M2(macOS 26.2)에서
/// 설치하고 게임으로 확인한 파일의 것 (2026-12-09, docs/NOTES.md).
public enum Pinned {
    /// Gcenx/macOS_Wine_builds wine-staging
    public static let wineStaging = "11.23"
    /// Sikarugir-App/dxvk (KosmicKrisp 위, macOS 26 이상)
    public static let dxvk = "3.2"
    /// Gcenx/DXVK-macOS (MoltenVK 위, macOS 26 미만)
    public static let dxvkMoltenVK = "1.10.3-20230507-repack"
    /// Sikarugir-App/mesa-kosmickrisp
    public static let kosmicKrisp = "20261128_1"
    /// pal1000/mesa-dist-win
    public static let mesa = "26.3.1"

    /// 받는 주소 → sha256
    static let checksums: [String: String] = [
        "https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.23/wine-staging-11.23-macos-x64.tar.xz":
            "a0ed1eb91bdb90e255c62c4ad60521ac4b7b88bbb8759775c61d8921ef5eed63",
        "https://github.com/Sikarugir-App/dxvk/releases/download/v3.2/dxvk-v3.2.tar.gz":
            "9ca5443315ccb6092bd15946db72b27c1df75a05abe2ec07582eff5ecb7f22c5",
        "https://github.com/Sikarugir-App/dxvk/releases/download/v3.2/dxvk-v3.2-gplasync.tar.gz":
            "651769e54808b2b21b2e10977b495e41dd503a93e3b198f81301723315dfafcc",
        "https://github.com/Gcenx/DXVK-macOS/releases/download/v1.10.3-20230507-repack/dxvk-macOS-async-v1.10.3-20230507-repack.tar.gz":
            "acd1520ad105d8ef124a09c8e11a259a5dc8bdc565ad18e0e52693f9807b2477",
        "https://github.com/Sikarugir-App/mesa-kosmickrisp/releases/download/20261128_1/kosmickrisp-x86_64.zip":
            "9b9243d2ddbb1ad33604123cf83ea0470efd2febbfa0c3ee2c8157f9d2a6ba72",
        "https://github.com/pal1000/mesa-dist-win/releases/download/26.3.1/mesa3d-26.3.1-release-msvc.7z":
            "64e84cf13d67dd354640bf443ed0445e6a83afd06a5729f0750b3744d633b3f1",
        "https://github.com/Gcenx/game-porting-toolkit/releases/download/Game-Porting-Toolkit-3.0-3/game-porting-toolkit-3.0-3.tar.xz":
            "d377683937340f914823dbb2e1252b329cbf834ff58907d0293db8cebf0e392e",
    ]

    /// 대조할 sha256: GitHub가 준 digest, 없으면 검증한 판의 값
    public static func expectedSHA256(for asset: GitHubAsset) -> String? {
        asset.sha256 ?? checksums[asset.browserDownloadURL]
    }

    /// 사용자가 `latest`를 주면 버전을 고정하지 않고 최신을 받는다
    public static let latestKeyword = "latest"
}
