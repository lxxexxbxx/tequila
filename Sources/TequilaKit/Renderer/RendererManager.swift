import Foundation

/// components/dxvk/<version>/component.json
public struct DXVKComponent: Codable, Equatable, Sendable {
    public var version: String
    public var tag: String
    public var assetURL: String
    public var sha256: String
    public var installedAt: Date
    /// x64/ 안의 DLL 파일 이름 (system32로 복사)
    public var x64: [String]
    /// x32/ 안의 DLL 파일 이름 (syswow64로 복사)
    public var x32: [String]

    /// gplasync 버전 버전 이름의 꼬리 (`3.2-gplasync`)
    public static let gplasyncSuffix = "-gplasync"

    /// 비동기 셰이더 컴파일 버전(gplasync)인가. 이 버전은 `DXVK_ASYNC=1`을 줘야 비동기로 동작함
    public static func isGPLAsync(_ version: String) -> Bool { version.hasSuffix(gplasyncSuffix) }

    public var isGPLAsync: Bool { Self.isGPLAsync(version) }

    /// 오버라이드할 DLL 이름 (확장자 없음, 정렬)
    public var dllNames: [String] {
        Array(Set((x64 + x32).map(DllOverrides.normalize))).sorted()
    }
}

public enum RendererEvent: Sendable {
    case usingInstalledDXVK(DXVKComponent)
    case selectedDXVK(tag: String, asset: GitHubAsset)
    case downloading(received: Int64, total: Int64)
    case downloaded
    case verified(sha256: String, checkedAgainstDigest: Bool)
    case installedDXVK(DXVKComponent)
    case foundMoltenVK(URL)
    case selectedKosmicKrisp(tag: String, asset: GitHubAsset)
    /// DXVK 2.x 이후가 쓸 Vulkan 드라이버. `downloaded`면 방금 받았음
    case usingKosmicKrisp(KosmicKrispComponent, downloaded: Bool)
    case backedUp(String)
    case copied(String)
    case restored(String)
    case overridesOnly
    /// 그 밖의 진행 한 줄 (Mesa 등)
    case info(String)
}

/// 렌더러 전환. DLL 오버라이드만 바꾸는 방식이라 전환이 빠르고 되돌리기 쉬움
public final class RendererManager: Sendable {
    public static let owner = "Gcenx"
    public static let repo = "DXVK-macOS"
    /// 버전을 찾을 저장소 순서. 기본(버전 미지정)은 첫 번째(DXVK-macOS 1.10 계열).
    /// Gcenx가 2.x 이후 맥용 DXVK는 Sikarugir-App/dxvk에 냄 (`--dxvk-version 3.2`)
    public static let sources: [(owner: String, repo: String)] = [(owner, repo), ("Sikarugir-App", "dxvk")]
    static let backupDirName = ".bottle-backup"

    /// 버전을 고르지 않았고 받아 둔 DXVK도 없을 때(새 기기) 받을 버전.
    /// DXVK-macOS 1.10 계열(MoltenVK)은 Unity 2022 게임에서 GPU가 멈춤(VK_ERROR_DEVICE_LOST, 2026-12-09 White).
    /// 3.2는 KosmicKrisp 위에서 같은 게임이 동작함. KosmicKrisp는 macOS 26 이상용이라 그보다 낮으면 1.10 계열
    public static let kosmicKrispMinimumMacOS = 26

    /// 버전을 고르지 않았을 때 받을 버전. nil이면 받아 둔 최신을 씀
    public static func defaultDXVKVersion(installed: [String], hasVulkanLoader: Bool, macOSVersion: OperatingSystemVersion) -> String? {
        guard installed.isEmpty else { return nil }
        return hasVulkanLoader && macOSVersion.majorVersion >= kosmicKrispMinimumMacOS ? Pinned.dxvk : Pinned.dxvkMoltenVK
    }

    let paths: Paths
    let runner: any ProcessRunner
    let github: GitHubReleaseClient

    public init(paths: Paths, runner: any ProcessRunner, github: GitHubReleaseClient = GitHubReleaseClient()) {
        self.paths = paths
        self.runner = runner
        self.github = github
    }

    // MARK: - DXVK 컴포넌트

    public func installedDXVK() -> [DXVKComponent] {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: paths.dxvkRoot, includingPropertiesForKeys: nil) else { return [] }
        return entries
            .compactMap { try? JSONFile.read(DXVKComponent.self, from: $0.appendingPathComponent("component.json")) }
            .sorted {
                let order = VersionOrder.compare($0.version, $1.version)
                // 같은 버전이면 기본 버전을 앞에 (버전을 안 고르면 기본 버전을 씀)
                return order != 0 ? order > 0 : (!$0.isGPLAsync && $1.isGPLAsync)
            }
    }

    /// 요청한 버전(없으면 설치된 최신, 그것도 없으면 GitHub 최신)을 준비함
    /// `3.2-gplasync`처럼 `-gplasync`를 붙이면 같은 릴리스의 gplasync 버전을 받아 `3.2-gplasync`로 따로 설치함
    public func ensureDXVK(version: String?, events: @escaping @Sendable (RendererEvent) -> Void) throws -> DXVKComponent {
        let wanted = version.map { $0.hasPrefix("v") ? String($0.dropFirst()) : $0 }
        let installed = installedDXVK()
        if let wanted, let found = installed.first(where: { $0.version == wanted }) {
            events(.usingInstalledDXVK(found))
            return found
        }
        if wanted == nil, let newest = installed.first {
            events(.usingInstalledDXVK(newest))
            return newest
        }

        let gplasync = wanted.map(DXVKComponent.isGPLAsync) ?? false
        let releaseVersion = wanted.map { gplasync ? String($0.dropLast(DXVKComponent.gplasyncSuffix.count)) : $0 }
        var match: GitHubRelease?
        var seen: [GitHubRelease] = []
        for source in wanted == nil ? Array(Self.sources.prefix(1)) : Self.sources {
            let found = try github.findRelease(owner: source.owner, repo: source.repo) { release in
                if let releaseVersion { return release.version == releaseVersion }
                return !release.draft && !release.prerelease && DXVKAssetMatcher.match(release.assets).asset != nil
            }
            seen += found.seen
            if let release = found.match { match = release; break }
        }
        guard let release = match else {
            let known = seen.prefix(8).map(\.version).joined(separator: ", ")
            throw TequilaError.user(L("DXVK 릴리스 \(wanted ?? "")을(를) 찾을 수 없습니다. 최근 릴리스: \(known)"))
        }
        guard let asset = DXVKAssetMatcher.match(release.assets, gplasync: gplasync).asset else {
            throw TequilaError.environment(L("DXVK 릴리스 \(release.tagName)에서 받을 파일을 고르지 못했습니다: \(release.assets.map(\.name).joined(separator: ", "))"))
        }
        events(.selectedDXVK(tag: release.tagName, asset: asset))

        // 런타임과 같은 방식: 캐시 → sha256 → 임시 디렉터리에서 풀고 옮기기
        let archive = paths.downloadsDir.appendingPathComponent(asset.name)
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
            throw TequilaError.environment(L("DXVK sha256 불일치 (기대 \(expected), 실제 \(sha)). 받은 파일은 휴지통으로 옮겼습니다"))
        }
        events(.verified(sha256: sha, checkedAgainstDigest: Pinned.expectedSHA256(for: asset) != nil))

        let work = try paths.makeTemporaryDirectory(prefix: "dxvk")
        defer { FileOps.removeTemporary(work) }
        let extracted = work.appendingPathComponent("extract", isDirectory: true)
        try Extractor(runner: runner).extract(archive, into: extracted)
        guard let x64 = Self.findDirectory(named: "x64", in: extracted), let x32 = Self.findDirectory(named: "x32", in: extracted) else {
            throw TequilaError.environment(L("DXVK 압축 안에서 x64/x32 디렉터리를 찾지 못했습니다: \(asset.name)"))
        }

        let installVersion = release.version + (gplasync ? DXVKComponent.gplasyncSuffix : "")
        let staging = work.appendingPathComponent(installVersion, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: x64, to: staging.appendingPathComponent("x64"))
        try FileManager.default.moveItem(at: x32, to: staging.appendingPathComponent("x32"))
        let component = DXVKComponent(
            version: installVersion,
            tag: release.tagName,
            assetURL: asset.browserDownloadURL,
            sha256: sha,
            installedAt: Date(),
            x64: Self.dlls(in: staging.appendingPathComponent("x64")),
            x32: Self.dlls(in: staging.appendingPathComponent("x32"))
        )
        guard !component.x64.isEmpty else {
            throw TequilaError.environment(L("DXVK x64 디렉터리에 DLL이 없습니다"))
        }
        try JSONFile.write(component, to: staging.appendingPathComponent("component.json"))
        try FileManager.default.createDirectory(at: paths.dxvkRoot, withIntermediateDirectories: true)
        let final = paths.dxvkDir(installVersion)
        if FileOps.exists(final) { try FileOps.trash(final) }
        try FileManager.default.moveItem(at: staging, to: final)
        events(.installedDXVK(component))
        return component
    }

    static func findDirectory(named name: String, in root: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else { return nil }
        for case let url as URL in enumerator where url.lastPathComponent == name && FileOps.isDirectory(url) {
            return url
        }
        return nil
    }

    static func dlls(in dir: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            .filter { $0.lowercased().hasSuffix(".dll") }
            .sorted()
    }

    // MARK: - MoltenVK

    /// 런타임 번들 안의 libMoltenVK.dylib. DXVK는 Vulkan(MoltenVK)이 있어야 동작함
    public static func moltenVK(in bundle: URL) -> URL? {
        let preferred = bundle.appendingPathComponent("Contents/Resources/wine/lib/libMoltenVK.dylib")
        if FileOps.exists(preferred) { return preferred }
        guard let enumerator = FileManager.default.enumerator(at: bundle, includingPropertiesForKeys: nil) else { return nil }
        for case let url as URL in enumerator where url.lastPathComponent == "libMoltenVK.dylib" {
            return url
        }
        return nil
    }

    // MARK: - 전환

    struct DllSlot {
        let archDir: String   // x64 / x32
        let windowsDir: String // system32 / syswow64
    }
    static let slots = [DllSlot(archDir: "x64", windowsDir: "system32"), DllSlot(archDir: "x32", windowsDir: "syswow64")]

    func windowsDir(_ name: String, prefix: URL) -> URL {
        prefix.appendingPathComponent("drive_c/windows/\(name)", isDirectory: true)
    }

    func backupDir(_ name: String, prefix: URL) -> URL {
        prefix.appendingPathComponent("\(Self.backupDirName)/\(name)", isDirectory: true)
    }

    /// 렌더러를 바꾸고 저장한 설정을 돌려줌
    @discardableResult
    public func switchRenderer(
        bottle name: String,
        to renderer: Renderer,
        dxvkVersion: String? = nil,
        restore: Bool = false,
        forceCopy: Bool = false,
        events: @escaping @Sendable (RendererEvent) -> Void = { _ in }
    ) throws -> BottleConfig {
        let store = BottleStore(paths: paths)
        var config = try store.load(name)
        let prefix = paths.prefixDir(name)
        guard FileOps.isDirectory(windowsDir("system32", prefix: prefix)) else {
            throw TequilaError.environment(L("보틀 \(name)의 prefix가 초기화되지 않았습니다. `tequila reset \(name)`"))
        }

        switch renderer {
        case .dxvk:
            if restore { throw TequilaError.user(L("--restore는 wined3d·d3dmetal로 되돌릴 때만 쓸 수 있습니다")) }
            let runtime = try RuntimeStore(paths: paths).resolve(config.runtime)
            let bundle = RuntimeStore(paths: paths).bundleURL(runtime)
            guard let mvk = Self.moltenVK(in: bundle) else {
                throw TequilaError.environment(L("이 런타임(\(runtime.id))은 Vulkan(MoltenVK)을 포함하지 않아 DXVK를 쓸 수 없습니다"))
            }
            let requested = dxvkVersion ?? (forceCopy ? config.dxvkVersion : nil)
            let component = try ensureDXVK(
                version: requested ?? Self.defaultDXVKVersion(
                    installed: installedDXVK().map(\.version),
                    hasVulkanLoader: KosmicKrispManager.vulkanLoader(in: bundle) != nil,
                    macOSVersion: ProcessInfo.processInfo.operatingSystemVersion
                ),
                events: events
            )
            if component.needsKosmicKrisp {
                guard KosmicKrispManager.vulkanLoader(in: bundle) != nil else {
                    throw TequilaError.environment(L("DXVK \(component.version)은 KosmicKrisp 드라이버를 Vulkan 로더로 불러 쓰는데, 이 런타임(\(runtime.id))에는 libvulkan.1.dylib가 없습니다. DXVK 1.10 계열을 쓰세요"))
                }
                let driver = try KosmicKrispManager(paths: paths, runner: runner, github: github).ensure(events: events)
                config.kosmicKrispVersion = driver.version
            } else {
                events(.foundMoltenVK(mvk))
                config.kosmicKrispVersion = nil
            }

            let alreadyCopied = !forceCopy
                && config.dxvkVersion == component.version
                && config.rendererDlls == component.dllNames
                && copiedFilesMatch(component, prefix: prefix)
            if alreadyCopied {
                events(.overridesOnly)
            } else {
                try copy(component, into: prefix, events: events)
            }
            config.renderer = .dxvk
            config.rendererDlls = component.dllNames
            config.dxvkVersion = component.version

        case .wined3d, .d3dmetal:
            if renderer == .d3dmetal {
                let runtime = try RuntimeStore(paths: paths).resolve(config.runtime)
                guard runtime.flavor.hasD3DMetal else {
                    throw TequilaError.user(L("D3DMetal은 gptk 런타임에서만 쓸 수 있습니다 (보틀 \(name)의 런타임: \(runtime.id)). `tequila runtime install --flavor gptk`로 설치하고 gptk 보틀을 새로 만드세요"))
                }
            }
            if restore {
                try restoreOriginals(config, prefix: prefix, events: events)
                config.rendererDlls = nil
                config.dxvkVersion = nil
                config.kosmicKrispVersion = nil
            } else {
                events(.overridesOnly)
            }
            config.renderer = renderer
        }
        try store.save(config)
        return config
    }

    /// prefix에 복사된 DLL이 컴포넌트 파일과 같은 크기인지 (빠른 확인)
    func copiedFilesMatch(_ component: DXVKComponent, prefix: URL) -> Bool {
        for slot in Self.slots {
            let files = slot.archDir == "x64" ? component.x64 : component.x32
            for file in files {
                let source = paths.dxvkDir(component.version).appendingPathComponent("\(slot.archDir)/\(file)")
                let target = windowsDir(slot.windowsDir, prefix: prefix).appendingPathComponent(file)
                if FileOps.fileSize(source) != FileOps.fileSize(target) { return false }
            }
        }
        return true
    }

    func copy(_ component: DXVKComponent, into prefix: URL, events: @Sendable (RendererEvent) -> Void) throws {
        let fm = FileManager.default
        for slot in Self.slots {
            let files = slot.archDir == "x64" ? component.x64 : component.x32
            let targetDir = windowsDir(slot.windowsDir, prefix: prefix)
            guard FileOps.isDirectory(targetDir) else {
                if files.isEmpty { continue }
                throw TequilaError.environment(L("\(slot.windowsDir) 디렉터리가 없습니다: \(targetDir.path)"))
            }
            let backup = backupDir(slot.windowsDir, prefix: prefix)
            for file in files {
                let source = paths.dxvkDir(component.version).appendingPathComponent("\(slot.archDir)/\(file)")
                let target = targetDir.appendingPathComponent(file)
                // 원본 백업. 이미 있으면 덮어쓰지 않음 (처음 원본을 지킴).
                // 원본이 없던 파일은 표시만 남김: 안 그러면 다음 전환 때 우리가 넣은 DXVK 파일을 원본으로 백업함
                let saved = backup.appendingPathComponent(file)
                let absent = Self.absentMarker(saved)
                if !FileOps.exists(saved) && !FileOps.exists(absent) {
                    try fm.createDirectory(at: backup, withIntermediateDirectories: true)
                    if FileOps.exists(target) {
                        try fm.copyItem(at: target, to: saved)
                        events(.backedUp("\(slot.windowsDir)/\(file)"))
                    } else {
                        try Data().write(to: absent)
                    }
                }
                try replace(target, with: source)
                events(.copied("\(slot.windowsDir)/\(file)"))
            }
        }
    }

    func restoreOriginals(_ config: BottleConfig, prefix: URL, events: @Sendable (RendererEvent) -> Void) throws {
        for slot in Self.slots {
            let backup = backupDir(slot.windowsDir, prefix: prefix)
            for file in Self.dlls(in: backup) {
                try replace(windowsDir(slot.windowsDir, prefix: prefix).appendingPathComponent(file), with: backup.appendingPathComponent(file))
                events(.restored("\(slot.windowsDir)/\(file)"))
            }
            // 원본이 없던 파일: 우리가 넣은 DXVK 복사본을 빼서 원래대로 없게 함 (components에 원본이 있는 복사본)
            let markers = ((try? FileManager.default.contentsOfDirectory(atPath: backup.path)) ?? []).filter { $0.hasSuffix(Self.absentSuffix) }
            for marker in markers {
                let file = String(marker.dropLast(Self.absentSuffix.count))
                let target = windowsDir(slot.windowsDir, prefix: prefix).appendingPathComponent(file)
                if FileOps.exists(target) { try FileManager.default.removeItem(at: target) }
                events(.restored(L("\(slot.windowsDir)/\(file) (원래 없던 파일이라 뺌)")))
            }
        }
    }

    static let absentSuffix = ".absent"

    /// 원본이 없던 DLL의 백업 자리 표시 (`d3d8.dll.absent`)
    static func absentMarker(_ saved: URL) -> URL {
        saved.deletingLastPathComponent().appendingPathComponent(saved.lastPathComponent + absentSuffix)
    }

    /// target을 source의 복사본으로 바꿈 (원자적 교체).
    func replace(_ target: URL, with source: URL) throws {
        let fm = FileManager.default
        let temp = target.deletingLastPathComponent().appendingPathComponent(".\(target.lastPathComponent).tequila-tmp")
        FileOps.removeTemporary(temp)
        try fm.copyItem(at: source, to: temp)
        if FileOps.exists(target) {
            _ = try fm.replaceItemAt(target, withItemAt: temp)
        } else {
            try fm.moveItem(at: temp, to: target)
        }
    }
}
