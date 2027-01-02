import Foundation

/// 런타임 종류를 추상화함. 소스는 Gcenx WineHQ 빌드와 Gcenx GPTK 빌드 (flavor로 고름).
public protocol RuntimeSource: Sendable {
    func availableReleases(flavor: WineFlavor, limit: Int) throws -> [AvailableRelease]
}

public struct AvailableRelease: Sendable, Equatable {
    public var release: GitHubRelease
    public var match: AssetMatch
    /// 11.18 이전 빌드는 GStreamer.framework를 시스템에 따로 설치해야 함
    public var needsSystemGStreamer: Bool

    public var version: String { release.version }
}

public enum InstallEvent: Sendable {
    case selected(version: String, asset: GitHubAsset)
    case alreadyInstalled(RuntimeInfo)
    case warning(String)
    case usingCachedDownload(URL)
    case downloading(received: Int64, total: Int64)
    case downloaded(URL)
    case verified(sha256: String, checkedAgainstDigest: Bool)
    case extracting
    case removedQuarantine(URL)
    case checkingWine(URL)
    case installed(RuntimeInfo, madeDefault: Bool)
}

/// Gcenx/macOS_Wine_builds(WineHQ)·Gcenx/game-porting-toolkit(GPTK) 런타임 설치·삭제.
public final class RuntimeManager: RuntimeSource, Sendable {
    public static let owner = "Gcenx"
    /// 이 버전부터 GStreamer.framework가 번들에 포함됨
    public static let bundledGStreamerSince = "11.18"

    public let paths: Paths
    public let store: RuntimeStore
    let runner: any ProcessRunner
    let github: GitHubReleaseClient

    public init(paths: Paths, runner: any ProcessRunner, github: GitHubReleaseClient = GitHubReleaseClient()) {
        self.paths = paths
        self.store = RuntimeStore(paths: paths)
        self.runner = runner
        self.github = github
    }

    // MARK: - 조회

    public static func describe(_ release: GitHubRelease, flavor: WineFlavor) -> AvailableRelease {
        AvailableRelease(
            release: release,
            match: WineAssetMatcher.match(release.assets, flavor: flavor),
            needsSystemGStreamer: flavor != .gptk && VersionOrder.compare(release.version, bundledGStreamerSince) < 0
        )
    }

    public func availableReleases(flavor: WineFlavor, limit: Int) throws -> [AvailableRelease] {
        let releases = try github.releases(owner: Self.owner, repo: flavor.repository, perPage: min(max(limit, 1), 100))
        return releases.filter { !$0.draft }.prefix(limit).map { Self.describe($0, flavor: flavor) }
    }

    /// 설치할 릴리스와 asset을 고름. version이 nil이면 해당 flavor가 있는 최신 정식 릴리스.
    public static func select(
        from releases: [GitHubRelease],
        version: String?,
        flavor: WineFlavor,
        assetName: String?
    ) throws -> (release: GitHubRelease, asset: GitHubAsset) {
        let release: GitHubRelease
        if let version {
            let wanted = version.hasPrefix("v") ? String(version.dropFirst()) : version
            guard let found = releases.first(where: { $0.version == wanted }) else {
                let known = releases.prefix(10).map(\.version).joined(separator: ", ")
                throw TequilaError.user(L("릴리스 \(wanted)을(를) 찾을 수 없습니다. 최근 릴리스: \(known)"))
            }
            release = found
        } else {
            let usable = releases.filter { !$0.draft && !$0.prerelease }
            if let assetName {
                guard let found = usable.first(where: { $0.assets.contains { $0.name == assetName } }) else {
                    throw TequilaError.user(L("asset \(assetName)을(를) 가진 릴리스를 찾을 수 없습니다"))
                }
                release = found
            } else {
                guard let found = usable.first(where: { WineAssetMatcher.match($0.assets, flavor: flavor).asset != nil }) else {
                    throw TequilaError.environment(L("\(flavor.rawValue) 빌드가 있는 릴리스를 찾지 못했습니다. `tequila runtime available`로 확인하세요"))
                }
                release = found
            }
        }

        if let assetName {
            guard let asset = release.assets.first(where: { $0.name == assetName }) else {
                throw TequilaError.user(L("릴리스 \(release.version)에 \(assetName)이(가) 없습니다. asset 목록:\n") + list(release.assets))
            }
            return (release, asset)
        }
        switch WineAssetMatcher.match(release.assets, flavor: flavor) {
        case .found(let asset):
            return (release, asset)
        case .none:
            throw TequilaError.environment(
                L("릴리스 \(release.version)에서 \(flavor.rawValue) 빌드를 찾지 못했습니다. --asset <이름>으로 직접 고르세요. asset 목록:\n") + list(release.assets)
            )
        case .ambiguous(let candidates):
            throw TequilaError.environment(
                L("릴리스 \(release.version)에 \(flavor.rawValue) 후보가 여럿입니다. --asset <이름>으로 고르세요:\n") + list(candidates)
            )
        }
    }

    private static func list(_ assets: [GitHubAsset]) -> String {
        assets.map { "  - \($0.name)" }.joined(separator: "\n")
    }

    // MARK: - 설치

    @discardableResult
    public func install(
        version: String?,
        flavor: WineFlavor,
        assetName: String? = nil,
        events: @escaping @Sendable (InstallEvent) -> Void
    ) throws -> RuntimeInfo {
        // 버전을 고르지 않으면 검증한 버전(staging만, `Pinned.wineStaging`), `latest`면 최신
        let version: String? = {
            if version == Pinned.latestKeyword { return nil }
            if version == nil, flavor == .staging, assetName == nil { return Pinned.wineStaging }
            return version
        }()
        // 버전을 지정했고 이미 설치돼 있으면 네트워크도 쓰지 않음
        if let version, assetName == nil {
            let id = RuntimeInfo.makeID(flavor: flavor, version: version.hasPrefix("v") ? String(version.dropFirst()) : version)
            if store.isInstalled(id), let info = try? store.runtime(id) {
                events(.alreadyInstalled(info))
                return info
            }
        }

        let wanted = version.map { $0.hasPrefix("v") ? String($0.dropFirst()) : $0 }
        let (_, seen) = try github.findRelease(owner: Self.owner, repo: flavor.repository) { release in
            if let wanted { return release.version == wanted }
            return !release.draft && !release.prerelease
                && (assetName.map { n in release.assets.contains { $0.name == n } } ?? (WineAssetMatcher.match(release.assets, flavor: flavor).asset != nil))
        }
        let (release, asset) = try Self.select(from: seen, version: version, flavor: flavor, assetName: assetName)
        let id = RuntimeInfo.makeID(flavor: flavor, version: release.version)
        events(.selected(version: release.version, asset: asset))

        if store.isInstalled(id) {
            let info = try store.runtime(id)
            events(.alreadyInstalled(info))
            return info
        }
        if flavor == .gptk {
            events(.warning(Self.gptkLicenseNotice))
        }
        if flavor != .gptk, VersionOrder.compare(release.version, Self.bundledGStreamerSince) < 0 {
            events(.warning(L("\(release.version)은(는) GStreamer.framework를 포함하지 않습니다. 동영상 재생에 시스템 GStreamer 설치가 필요할 수 있습니다 (\(Self.bundledGStreamerSince) 이상 권장)")))
        }

        // 1. 다운로드 (같은 크기 파일이 캐시에 있으면 생략)
        guard let url = URL(string: asset.browserDownloadURL) else {
            throw TequilaError.environment(L("asset URL이 잘못됐습니다: \(asset.browserDownloadURL)"))
        }
        let archive = paths.downloadsDir.appendingPathComponent(asset.name)
        if FileOps.fileSize(archive) == asset.size {
            events(.usingCachedDownload(archive))
        } else {
            try Downloader.download(from: url, to: archive) { received, total in
                events(.downloading(received: received, total: total > 0 ? total : asset.size))
            }
            events(.downloaded(archive))
        }

        // 2. sha256 확인
        let sha = try FileOps.sha256(of: archive)
        if let expected = Pinned.expectedSHA256(for: asset) {
            guard expected == sha else {
                _ = try? FileOps.trash(archive)
                throw TequilaError.environment(L("sha256 불일치로 설치를 중단합니다 (기대 \(expected), 실제 \(sha)). 받은 파일은 휴지통으로 옮겼습니다"))
            }
        }
        events(.verified(sha256: sha, checkedAgainstDigest: Pinned.expectedSHA256(for: asset) != nil))

        // 3. 임시 디렉터리에서 풀고 조립한 뒤 한 번에 옮김. 실패하면 임시 디렉터리만 지움
        let work = try paths.makeTemporaryDirectory(prefix: "install-\(id)")
        defer { FileOps.removeTemporary(work) }

        events(.extracting)
        let extracted = work.appendingPathComponent("extract", isDirectory: true)
        try Extractor(runner: runner).extract(archive, into: extracted)
        let bundles = Extractor.findItems(withExtension: "app", in: extracted, maxDepth: 3)
        guard let bundle = bundles.first else {
            throw TequilaError.environment(L("압축 안에서 .app 번들을 찾지 못했습니다: \(asset.name)"))
        }
        if bundles.count > 1 {
            events(.warning(L("번들이 여러 개라 첫 번째를 씁니다: \(bundles.map(\.lastPathComponent).joined(separator: ", "))")))
        }

        let staging = work.appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let stagedBundle = staging.appendingPathComponent(bundle.lastPathComponent, isDirectory: true)
        try FileManager.default.moveItem(at: bundle, to: stagedBundle)

        _ = try runner.run(ProcessRequest(executable: "/usr/bin/xattr", arguments: ["-dr", "com.apple.quarantine", stagedBundle.path]))
        let remaining = FileOps.countItems(withExtendedAttribute: "com.apple.quarantine", under: stagedBundle)
        guard remaining == 0 else {
            throw TequilaError.environment(L("quarantine 속성을 지우지 못했습니다 (\(remaining)개 남음)"))
        }
        events(.removedQuarantine(stagedBundle))

        guard let binaries = WineBinaryLocator.locate(in: stagedBundle) else {
            throw TequilaError.environment(L("번들 안에서 wine 바이너리를 찾지 못했습니다: \(stagedBundle.lastPathComponent)"))
        }
        events(.checkingWine(binaries.wine))
        var versionString = try wineVersion(binaries.wine)
        if let d3dmetal = Self.d3dMetalVersion(in: stagedBundle) {
            versionString += " · D3DMetal \(d3dmetal)"
        }

        let info = RuntimeInfo(
            id: id,
            source: flavor.sourceID,
            flavor: flavor,
            version: release.version,
            assetURL: asset.browserDownloadURL,
            sha256: sha,
            bundlePath: stagedBundle.lastPathComponent,
            wineBinary: WineBinaryLocator.relativePath(binaries.wine, to: staging),
            wineserverBinary: WineBinaryLocator.relativePath(binaries.wineserver, to: staging),
            wineVersionString: versionString,
            installedAt: Date()
        )
        try JSONFile.write(info, to: staging.appendingPathComponent("runtime.json"))

        try FileManager.default.createDirectory(at: paths.runtimesDir, withIntermediateDirectories: true)
        let final = paths.runtimeDir(id)
        guard !FileOps.exists(final) else {
            throw TequilaError.environment(L("이미 같은 이름의 디렉터리가 있습니다: \(final.path)"))
        }
        try FileManager.default.moveItem(at: staging, to: final)

        // 4. 런타임이 하나뿐이거나 기본값이 비어 있으면 기본 런타임으로 지정
        var madeDefault = false
        let defaultID = store.defaultRuntimeID()
        if store.installed().count == 1 || defaultID == nil || !(defaultID.map(store.isInstalled) ?? false) {
            try store.setDefault(id)
            madeDefault = true
        }
        events(.installed(info, madeDefault: madeDefault))
        return info
    }

    public static let gptkLicenseNotice =
        L("GPTK의 D3DMetal은 애플 Game Porting Toolkit 라이선스를 따릅니다 (게임 개발·테스트·평가용, 비상업 재배포만 허용)")

    /// 번들 안 D3DMetal.framework의 버전 (gptk 런타임). 없으면 nil
    public static func d3dMetalVersion(in bundle: URL) -> String? {
        let plist = bundle.appendingPathComponent("Contents/Resources/wine/lib/external/D3DMetal.framework/Versions/A/Resources/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return dict["CFBundleShortVersionString"] as? String
    }

    /// `wine --version` 결과. 실패하면 설치 실패.
    public func wineVersion(_ wine: URL) throws -> String {
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("WINE") }
        env["WINEDEBUG"] = "-all"
        let result = try runner.run(ProcessRequest(executable: wine.path, arguments: ["--version"], environment: env))
        let text = result.trimmedOutput
        guard result.succeeded, !text.isEmpty else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw TequilaError.environment(L("wine --version 실행 실패 (종료 코드 \(result.exitCode))\(detail.isEmpty ? "" : ": \(detail)"). Rosetta 2가 설치돼 있는지 확인하세요"))
        }
        return text.split(separator: "\n").first.map(String.init) ?? text
    }

    // MARK: - 삭제

    /// 휴지통으로 옮김. 사용 중인 보틀이 있으면 거부함
    @discardableResult
    public func remove(_ id: String) throws -> URL? {
        _ = try store.runtime(id)
        let defaultID = store.defaultRuntimeID()
        let users = BottleStore(paths: paths).runtimeUsage(defaultRuntime: defaultID)[id] ?? []
        guard users.isEmpty else {
            throw TequilaError.user(L("런타임 \(id)을(를) 쓰는 보틀이 있어 삭제할 수 없습니다: \(users.joined(separator: ", "))"))
        }
        let trashed = try FileOps.trash(paths.runtimeDir(id))
        if defaultID == id {
            let remaining = store.installed()
            try store.setDefault(remaining.count == 1 ? remaining[0].id : nil)
        }
        return trashed
    }
}

extension InstallEvent {
    /// 사람이 읽을 한 줄. 다운로드 진행(downloading)은 nil: `fraction`을 씀
    public var message: String? {
        switch self {
        case .selected(let version, let asset): return L("릴리스 \(version): \(asset.name) (\(FileOps.formatBytes(asset.size)))")
        case .alreadyInstalled(let info): return L("이미 설치됨: \(info.id) (\(info.wineVersionString))")
        case .warning(let text): return L("경고: \(text)")
        case .usingCachedDownload(let url): return L("캐시 사용: \(url.lastPathComponent)")
        case .downloading: return nil
        case .downloaded: return L("다운로드 완료")
        case .verified(let sha, let checked): return checked ? L("sha256 일치: \(sha)") : L("sha256 (API digest 없음, 기록만): \(sha)")
        case .extracting: return L("압축 해제 중…")
        case .removedQuarantine: return L("quarantine 속성 제거")
        case .checkingWine(let url): return L("wine 확인: \(url.lastPathComponent) --version")
        case .installed(let info, let madeDefault):
            return L("설치 완료: \(info.id) (\(info.wineVersionString))") + (madeDefault ? L(": 기본 런타임으로 지정") : "")
        }
    }

    /// 다운로드 진행률 (0...1). 다운로드 이벤트가 아니면 nil
    public var fraction: Double? {
        guard case .downloading(let received, let total) = self, total > 0 else { return nil }
        return Double(received) / Double(total)
    }
}
