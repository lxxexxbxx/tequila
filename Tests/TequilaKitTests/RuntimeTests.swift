import Foundation
import Testing
@testable import TequilaKit

@Suite("GitHub 릴리스 asset 매칭")
struct AssetMatchingTests {
    let releases: [GitHubRelease]

    init() throws {
        releases = try GitHubReleaseClient.decodeReleases(Fixtures.data("gcenx-wine-releases.json"))
    }

    @Test func fixtureDecodes() {
        #expect(releases.count == 15)
        #expect(releases[0].tagName == "11.23")
        #expect(releases[0].assets.first?.sha256?.count == 64)
    }

    @Test func picksStagingForEveryRelease() {
        for release in releases where release.version != "11.0_1" {
            let asset = WineAssetMatcher.match(release.assets, flavor: .staging).asset
            #expect(asset?.name == "wine-staging-\(release.version)-macos-x64.tar.xz")
        }
    }

    @Test func picksDevelAndStable() {
        #expect(WineAssetMatcher.match(releases[0].assets, flavor: .devel).asset?.name == "wine-devel-11.23-macos-x64.tar.xz")
        let stable = releases.first { $0.version == "11.0_1" }!
        #expect(WineAssetMatcher.match(stable.assets, flavor: .stable).asset?.name == "wine-stable-11.0_1-macos-x64.tar.xz")
        #expect(WineAssetMatcher.match(stable.assets, flavor: .staging) == .none)
    }

    @Test func narrowsAmbiguousCandidates() {
        let assets = [
            GitHubAsset(name: "wine-staging-12.0-linux.tar.xz", size: 1, browserDownloadURL: "x"),
            GitHubAsset(name: "wine-staging-12.0-macos-arm64.tar.xz", size: 1, browserDownloadURL: "x"),
            GitHubAsset(name: "wine-staging-12.0-macos-x64.tar.xz", size: 1, browserDownloadURL: "x"),
            GitHubAsset(name: "wine-staging-12.0-macos-x64.pkg", size: 1, browserDownloadURL: "x"),
        ]
        #expect(WineAssetMatcher.match(assets, flavor: .staging).asset?.name == "wine-staging-12.0-macos-x64.tar.xz")
    }

    @Test func reportsAmbiguity() {
        let assets = [
            GitHubAsset(name: "wine-staging-12.0-macos-x64.tar.xz", size: 1, browserDownloadURL: "x"),
            GitHubAsset(name: "wine-staging-12.0-macos-x64-debug.tar.xz", size: 1, browserDownloadURL: "x"),
        ]
        guard case .ambiguous(let list) = WineAssetMatcher.match(assets, flavor: .staging) else {
            Issue.record("모호함을 보고해야 함")
            return
        }
        #expect(list.count == 2)
    }

    @Test func selectsLatestByDefault() throws {
        let (release, asset) = try RuntimeManager.select(from: releases, version: nil, flavor: .staging, assetName: nil)
        #expect(release.version == "11.23")
        #expect(asset.sha256 == "a0ed1eb91bdb90e255c62c4ad60521ac4b7b88bbb8759775c61d8921ef5eed63")
    }

    @Test func selectsLatestStableSkippingReleasesWithoutIt() throws {
        let (release, _) = try RuntimeManager.select(from: releases, version: nil, flavor: .stable, assetName: nil)
        #expect(release.version == "11.0_1")
    }

    @Test func selectsExplicitVersionAndAsset() throws {
        let (release, asset) = try RuntimeManager.select(from: releases, version: "v11.18", flavor: .staging, assetName: nil)
        #expect(release.version == "11.18")
        #expect(asset.name == "wine-staging-11.18-macos-x64.tar.xz")
        let (_, devel) = try RuntimeManager.select(from: releases, version: "11.18", flavor: .staging, assetName: "wine-devel-11.18-macos-x64.tar.xz")
        #expect(devel.name == "wine-devel-11.18-macos-x64.tar.xz")
    }

    @Test func unknownVersionIsUserError() {
        do {
            _ = try RuntimeManager.select(from: releases, version: "99.9", flavor: .staging, assetName: nil)
            Issue.record("오류가 나야 함")
        } catch let e as TequilaError {
            #expect(e.kind == .user)
        } catch {
            Issue.record("\(error)")
        }
    }

    @Test func missingFlavorInReleaseListsAssets() {
        do {
            _ = try RuntimeManager.select(from: releases, version: "11.0_1", flavor: .staging, assetName: nil)
            Issue.record("오류가 나야 함")
        } catch let e as TequilaError {
            #expect(e.message.contains("wine-stable-11.0_1-macos-x64.tar.xz"))
            #expect(e.message.contains("--asset"))
        } catch {
            Issue.record("\(error)")
        }
    }

    @Test func marksOldReleasesAsNeedingGStreamer() {
        let old = releases.first { $0.version == "11.17" }!
        let new = releases.first { $0.version == "11.18" }!
        #expect(RuntimeManager.describe(old, flavor: .staging).needsSystemGStreamer)
        #expect(!RuntimeManager.describe(new, flavor: .staging).needsSystemGStreamer)
    }

    @Test func dxvkMatcherSkipsBuiltinAndCrossOver() throws {
        let dxvk = try GitHubReleaseClient.decodeReleases(Fixtures.data("gcenx-dxvk-releases.json"))
        let repack = dxvk.first { $0.tagName == "v1.10.3-20230507-repack" }!
        #expect(DXVKAssetMatcher.match(repack.assets).asset?.name == "dxvk-macOS-async-v1.10.3-20230507-repack.tar.gz")
        let crossover = dxvk.first { $0.tagName == "v1.10.3-20230402" }!
        #expect(DXVKAssetMatcher.match(crossover.assets).asset?.name == "dxvk-macOS-async-v1.10.3-20230402.tar.gz")
    }

    @Test func dxvkMatcherPrefersPlainOverGplasync() {
        func asset(_ name: String) -> GitHubAsset { GitHubAsset(name: name, size: 1, browserDownloadURL: "x") }
        let release = GitHubRelease(
            tagName: "v3.2", name: nil, draft: false, prerelease: false, publishedAt: nil,
            assets: [asset("dxvk-v3.2-gplasync.tar.gz"), asset("dxvk-v3.2.tar.gz")]
        )
        #expect(release.version == "3.2")
        #expect(DXVKAssetMatcher.match(release.assets).asset?.name == "dxvk-v3.2.tar.gz")
        #expect(DXVKAssetMatcher.match([asset("dxvk-v3.2-gplasync.tar.gz")]).asset?.name == "dxvk-v3.2-gplasync.tar.gz")
        #expect(DXVKAssetMatcher.match(release.assets, gplasync: true).asset?.name == "dxvk-v3.2-gplasync.tar.gz")
        #expect(DXVKAssetMatcher.match([asset("dxvk-v3.2.tar.gz")], gplasync: true) == .none)
        #expect(RendererManager.sources.first?.repo == "DXVK-macOS")
        #expect(RendererManager.sources.map(\.repo).contains("dxvk"))
    }
}

@Suite("런타임 저장소")
struct RuntimeStoreTests {
    static func sampleInfo(id: String = "staging-11.23", source: String = "gcenx-winehq") -> RuntimeInfo {
        RuntimeInfo(
            id: id, source: source, flavor: .staging, version: "11.23",
            assetURL: "https://example.invalid/wine.tar.xz", sha256: String(repeating: "a", count: 64),
            bundlePath: "Wine Staging.app",
            wineBinary: "Wine Staging.app/Contents/Resources/wine/bin/wine",
            wineserverBinary: "Wine Staging.app/Contents/Resources/wine/bin/wineserver",
            wineVersionString: "wine-11.23 (Staging)",
            installedAt: Date(timeIntervalSince1970: 1_796_558_400)
        )
    }

    @Test func runtimeJSONRoundTrip() throws {
        let home = try TempHome()
        let info = Self.sampleInfo()
        try JSONFile.write(info, to: home.paths.runtimeInfoFile(info.id))
        let text = try String(contentsOf: home.paths.runtimeInfoFile(info.id), encoding: .utf8)
        #expect(text.contains("\"installedAt\" : \"2026-12-06T12:00:00Z\""))
        #expect(text.contains("\"wineBinary\" : \"Wine Staging.app/Contents/Resources/wine/bin/wine\""))
        #expect(try JSONFile.read(RuntimeInfo.self, from: home.paths.runtimeInfoFile(info.id)) == info)
    }

    @Test func rejectsUnknownSource() throws {
        let home = try TempHome()
        let info = Self.sampleInfo(source: "crossover")
        try JSONFile.write(info, to: home.paths.runtimeInfoFile(info.id))
        let store = RuntimeStore(paths: home.paths)
        #expect(throws: TequilaError.environment("지원하지 않는 런타임: staging-11.23 (source=crossover)")) {
            try store.runtime(info.id)
        }
    }

    @Test func resolveUsesDefault() throws {
        let home = try TempHome()
        let store = RuntimeStore(paths: home.paths)
        #expect(throws: TequilaError.self) { try store.resolve(nil) }
        try JSONFile.write(Self.sampleInfo(), to: home.paths.runtimeInfoFile("staging-11.23"))
        try store.setDefault("staging-11.23")
        #expect(try store.resolve(nil).id == "staging-11.23")
        #expect(throws: TequilaError.self) { try store.setDefault("devel-1.0") }
    }

    @Test func removeRefusesWhenBottlesUseRuntime() throws {
        let home = try TempHome()
        try JSONFile.write(Self.sampleInfo(), to: home.paths.runtimeInfoFile("staging-11.23"))
        try RuntimeStore(paths: home.paths).setDefault("staging-11.23")
        try BottleStore(paths: home.paths).save(BottleConfig(name: "jp", runtime: nil))
        let manager = RuntimeManager(paths: home.paths, runner: FakeProcessRunner())
        do {
            try manager.remove("staging-11.23")
            Issue.record("거부해야 함")
        } catch let e as TequilaError {
            #expect(e.kind == .user)
            #expect(e.message.contains("jp"))
        }
        #expect(FileOps.exists(home.paths.runtimeDir("staging-11.23")))
    }

    @Test func locatesWineBinaries() throws {
        let home = try TempHome()
        let fm = FileManager.default
        func makeExecutable(_ url: URL) throws {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            fm.createFile(atPath: url.path, contents: Data("#!/bin/sh\n".utf8), attributes: [.posixPermissions: 0o755])
        }
        // 표준 위치
        let std = home.url.appendingPathComponent("A.app")
        try makeExecutable(std.appendingPathComponent("Contents/Resources/wine/bin/wine"))
        try makeExecutable(std.appendingPathComponent("Contents/Resources/wine/bin/wineserver"))
        #expect(WineBinaryLocator.locate(in: std)?.wine.lastPathComponent == "wine")

        // wine64만 있는 경우
        let w64 = home.url.appendingPathComponent("B.app")
        try makeExecutable(w64.appendingPathComponent("Contents/Resources/wine/bin/wine64"))
        try makeExecutable(w64.appendingPathComponent("Contents/Resources/wine/bin/wineserver"))
        #expect(WineBinaryLocator.locate(in: w64)?.wine.lastPathComponent == "wine64")

        // 다른 구조 — 재귀 탐색
        let odd = home.url.appendingPathComponent("C.app")
        try makeExecutable(odd.appendingPathComponent("Contents/SharedSupport/bin/wine"))
        try makeExecutable(odd.appendingPathComponent("Contents/SharedSupport/bin/wineserver"))
        let found = WineBinaryLocator.locate(in: odd)
        #expect(found.map { WineBinaryLocator.relativePath($0.wine, to: home.url) } == "C.app/Contents/SharedSupport/bin/wine")

        // wineserver가 없으면 실패
        let broken = home.url.appendingPathComponent("D.app")
        try makeExecutable(broken.appendingPathComponent("Contents/Resources/wine/bin/wine"))
        #expect(WineBinaryLocator.locate(in: broken) == nil)
    }
}
