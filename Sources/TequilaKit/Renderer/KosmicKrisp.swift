import Foundation

/// components/kosmickrisp/<버전>/component.json
///
/// KosmicKrisp는 Metal 위에서 도는 Mesa의 Vulkan 드라이버임. Gcenx가 Sikarugir-App/dxvk에 내는 DXVK 2.x 이후는
/// Vulkan 1.3과 `shaderCullDistance`를 요구해 런타임의 MoltenVK로는 어댑터를 못 찾고(`No adapters found`) 시작하지 못함
/// 런타임에 들어 있는 Vulkan 로더(libvulkan.1.dylib)에 `VK_DRIVER_FILES`로 이 드라이버의 ICD를 알려 보틀마다 바꿔 씀
public struct KosmicKrispComponent: Codable, Equatable, Sendable {
    /// 릴리스 태그 (예: 20261128_1)
    public var version: String
    public var assetURL: String
    public var sha256: String
    public var installedAt: Date

    public static let icdFileName = "kosmickrisp_mesa_icd.json"
    public static let libraryName = "libvulkan_kosmickrisp.dylib"
}

/// KosmicKrisp 받기·설치. DXVK와 같은 방식(캐시 → sha256 → 임시 폴더에서 풀고 옮기기)
public final class KosmicKrispManager: Sendable {
    public static let owner = "Sikarugir-App"
    public static let repo = "mesa-kosmickrisp"
    /// Wine이 x86_64(Rosetta)로 돌므로 x86_64 버전을 씀
    public static let assetName = "kosmickrisp-x86_64.zip"

    let paths: Paths
    let runner: any ProcessRunner
    let github: GitHubReleaseClient

    public init(paths: Paths, runner: any ProcessRunner, github: GitHubReleaseClient = GitHubReleaseClient()) {
        self.paths = paths
        self.runner = runner
        self.github = github
    }

    /// 설치된 것 중 가장 새 버전 (받지 않음)
    public static func newestInstalled(paths: Paths) -> String? {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: paths.kosmicKrispRoot.path) else { return nil }
        return entries.filter { FileOps.exists(paths.kosmicKrispICD($0)) }
            .max { VersionOrder.compare($0, $1) < 0 }
    }

    /// 설치된 것, 새 버전부터
    public func installed() -> [KosmicKrispComponent] {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: paths.kosmicKrispRoot, includingPropertiesForKeys: nil) else { return [] }
        return entries
            .compactMap { try? JSONFile.read(KosmicKrispComponent.self, from: $0.appendingPathComponent("component.json")) }
            .filter { FileOps.exists(paths.kosmicKrispICD($0.version)) }
            .sorted { VersionOrder.compare($0.version, $1.version) > 0 }
    }

    /// 설치된 최신을 쓰고, 없으면 검증한 버전(`Pinned.kosmicKrisp`), 그것이 GitHub에 없으면 최신 릴리스를 받음
    public func ensure(events: @escaping @Sendable (RendererEvent) -> Void) throws -> KosmicKrispComponent {
        if let newest = installed().first {
            events(.usingKosmicKrisp(newest, downloaded: false))
            return newest
        }
        let seen = try github.releases(owner: Self.owner, repo: Self.repo)
        guard let release = Self.pick(seen), let asset = release.assets.first(where: { $0.name == Self.assetName }) else {
            let known = seen.prefix(5).map(\.tagName).joined(separator: ", ")
            throw TequilaError.environment(L("\(Self.owner)/\(Self.repo)에서 \(Self.assetName)이 있는 릴리스를 찾지 못했습니다. 최근 릴리스: \(known)"))
        }
        events(.selectedKosmicKrisp(tag: release.tagName, asset: asset))

        let archive = paths.downloadsDir.appendingPathComponent("kosmickrisp-\(release.tagName)-x86_64.zip")
        if FileOps.fileSize(archive) != asset.size {
            guard let url = URL(string: asset.browserDownloadURL) else {
                throw TequilaError.environment(L("asset URL이 잘못됐습니다: \(asset.browserDownloadURL)"))
            }
            try Downloader.download(from: url, to: archive) { received, total in
                events(.downloading(received: received, total: total > 0 ? total : asset.size))
            }
            events(.downloaded)
        }
        let sha = try FileOps.sha256(of: archive)
        if let expected = Pinned.expectedSHA256(for: asset), expected != sha {
            _ = try? FileOps.trash(archive)
            throw TequilaError.environment(L("KosmicKrisp sha256 불일치 (기대 \(expected), 실제 \(sha)). 받은 파일은 휴지통으로 옮겼습니다"))
        }
        events(.verified(sha256: sha, checkedAgainstDigest: Pinned.expectedSHA256(for: asset) != nil))

        let work = try paths.makeTemporaryDirectory(prefix: "kosmickrisp")
        defer { FileOps.removeTemporary(work) }
        let staging = work.appendingPathComponent(release.tagName, isDirectory: true)
        let result = try runner.run(ProcessRequest(executable: "/usr/bin/ditto", arguments: ["-x", "-k", archive.path, staging.path]))
        guard result.exitCode == 0 else {
            throw TequilaError.environment(L("KosmicKrisp 압축을 풀지 못했습니다 (ditto 종료 코드 \(result.exitCode)): \(result.stderr)"))
        }
        let library = staging.appendingPathComponent(KosmicKrispComponent.libraryName)
        guard FileOps.exists(staging.appendingPathComponent(KosmicKrispComponent.icdFileName)), FileOps.exists(library) else {
            throw TequilaError.environment(L("KosmicKrisp 압축 안에 \(KosmicKrispComponent.icdFileName)·\(KosmicKrispComponent.libraryName)이 없습니다"))
        }
        // 배포본은 서명이 없음. 다른 dylib처럼 ad-hoc 서명해 둠
        let sign = try runner.run(ProcessRequest(executable: "/usr/bin/codesign", arguments: ["-s", "-", "-f", library.path]))
        guard sign.exitCode == 0 else {
            throw TequilaError.environment(L("KosmicKrisp 서명(ad-hoc)에 실패했습니다: \(sign.stderr)"))
        }

        let component = KosmicKrispComponent(version: release.tagName, assetURL: asset.browserDownloadURL, sha256: sha, installedAt: Date())
        try JSONFile.write(component, to: staging.appendingPathComponent("component.json"))
        try FileManager.default.createDirectory(at: paths.kosmicKrispRoot, withIntermediateDirectories: true)
        let final = paths.kosmicKrispDir(release.tagName)
        if FileOps.exists(final) { try FileOps.trash(final) }
        try FileManager.default.moveItem(at: staging, to: final)
        events(.usingKosmicKrisp(component, downloaded: true))
        return component
    }

    /// 받을 릴리스: x86_64 버전이 있는 정식 릴리스 중 가장 늦게 낸 것. 목록 API는 발행 순이 아님
    /// (같은 날짜의 수정 버전 `20261128_1`이 `20261128`보다 뒤에 나옴)
    /// 검증한 버전이 있으면 그것, 없으면 최신
    static func pick(_ releases: [GitHubRelease]) -> GitHubRelease? {
        releases.first { $0.tagName == Pinned.kosmicKrisp && $0.assets.contains { $0.name == assetName } } ?? latest(releases)
    }

    static func latest(_ releases: [GitHubRelease]) -> GitHubRelease? {
        releases
            .filter { !$0.draft && !$0.prerelease && $0.assets.contains { $0.name == assetName } }
            .max { a, b in
                let (x, y) = (a.publishedAt ?? "", b.publishedAt ?? "")
                return x != y ? x < y : VersionOrder.compare(a.tagName, b.tagName) < 0
            }
    }

    /// 런타임 번들 안의 Vulkan 로더. 이것이 `VK_DRIVER_FILES`를 읽어 드라이버를 고름
    public static func vulkanLoader(in bundle: URL) -> URL? {
        let loader = bundle.appendingPathComponent("Contents/Resources/wine/lib/libvulkan.1.dylib")
        return FileOps.exists(loader) ? loader : nil
    }
}

extension DXVKComponent {
    /// Sikarugir-App/dxvk의 2.x 이후는 KosmicKrisp가 있어야 함 (MoltenVK에서는 어댑터를 못 찾음)
    public var needsKosmicKrisp: Bool { VersionOrder.compare(version, "2") >= 0 }
}
