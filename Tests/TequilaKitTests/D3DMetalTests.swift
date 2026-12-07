import Foundation
import Testing
@testable import TequilaKit

@Suite("GPTK 런타임과 D3DMetal 렌더러")
struct D3DMetalTests {
    static func gptkInfo() -> RuntimeInfo {
        RuntimeInfo(
            id: "gptk-3.0-3", source: "gcenx-gptk", flavor: .gptk, version: "3.0-3",
            assetURL: "https://example.invalid/gptk.tar.xz", sha256: String(repeating: "b", count: 64),
            bundlePath: "Game Porting Toolkit.app",
            wineBinary: "Game Porting Toolkit.app/Contents/Resources/wine/bin/wine64",
            wineserverBinary: "Game Porting Toolkit.app/Contents/Resources/wine/bin/wineserver",
            wineVersionString: "wine-7.7 (Game Porting Toolkit 1.1) · D3DMetal 3.0",
            installedAt: Date(timeIntervalSince1970: 1_796_558_400)
        )
    }

    /// staging-11.23(기본)과 gptk-3.0-3이 설치된 홈
    static func homeWithRuntimes() throws -> TempHome {
        let home = try TempHome()
        try JSONFile.write(RuntimeStoreTests.sampleInfo(), to: home.paths.runtimeInfoFile("staging-11.23"))
        try JSONFile.write(gptkInfo(), to: home.paths.runtimeInfoFile("gptk-3.0-3"))
        try RuntimeStore(paths: home.paths).setDefault("staging-11.23")
        return home
    }

    static func initializePrefix(_ home: TempHome, bottle: String) throws {
        try FileManager.default.createDirectory(
            at: home.paths.prefixDir(bottle).appendingPathComponent("drive_c/windows/system32"), withIntermediateDirectories: true
        )
    }

    @Test func gptkReleaseVersionAndAsset() {
        let release = GitHubRelease(
            tagName: "Game-Porting-Toolkit-3.0-3", name: "Game Porting Toolkit 3.0-3", draft: false, prerelease: false,
            publishedAt: "2026-03-03T13:14:18Z",
            assets: [GitHubAsset(name: "game-porting-toolkit-3.0-3.tar.xz", size: 239_200_808, browserDownloadURL: "x")]
        )
        #expect(release.version == "3.0-3")
        #expect(WineAssetMatcher.match(release.assets, flavor: .gptk).asset?.name == "game-porting-toolkit-3.0-3.tar.xz")
        #expect(WineAssetMatcher.match(release.assets, flavor: .staging) == .none)
        #expect(!RuntimeManager.describe(release, flavor: .gptk).needsSystemGStreamer)
        #expect(RuntimeInfo.makeID(flavor: .gptk, version: release.version) == "gptk-3.0-3")
        #expect(SetupFile.parseRuntimeID("gptk-3.0-3") == SetupFile.RuntimeRef(flavor: .gptk, version: "3.0-3"))
    }

    @Test func otherTagFormsKeepTheirVersion() {
        func version(_ tag: String) -> String {
            GitHubRelease(tagName: tag, name: nil, draft: false, prerelease: false, publishedAt: nil, assets: []).version
        }
        #expect(version("11.23") == "11.23")
        #expect(version("v1.10.3-20230507-repack") == "1.10.3-20230507-repack")
        #expect(version("Game-Porting-Toolkit-1.1-gstreamer") == "1.1-gstreamer")
    }

    @Test func flavorSourcesAndRepositories() {
        #expect(WineFlavor.gptk.sourceID == "gcenx-gptk")
        #expect(WineFlavor.staging.sourceID == "gcenx-winehq")
        #expect(WineFlavor.gptk.repository == "game-porting-toolkit")
        #expect(WineFlavor.devel.repository == "macOS_Wine_builds")
    }

    @Test func storeAcceptsGPTKRuntime() throws {
        let home = try Self.homeWithRuntimes()
        #expect(try RuntimeStore(paths: home.paths).runtime("gptk-3.0-3").flavor == .gptk)
    }

    @Test func rendererSupportAndDefault() {
        #expect(Renderer.d3dmetal.isSupported(by: .gptk))
        #expect(!Renderer.d3dmetal.isSupported(by: .staging))
        #expect(Renderer.dxvk.isSupported(by: .staging))
        #expect(Renderer.preferred(for: .gptk) == .d3dmetal)
        #expect(Renderer.preferred(for: .stable) == .wined3d)
    }

    @Test func d3dmetalUsesBuiltinDllsAndAdvertisesAVX() {
        let config = BottleConfig(name: "g", runtime: "gptk-3.0-3", renderer: .d3dmetal, rendererDlls: ["d3d11", "dxgi"])
        #expect(RendererOverrides.overrides(for: config) == ["d3d11": "b", "dxgi": "b"])
        #expect(RendererOverrides.environment(for: config) == ["ROSETTA_ADVERTISE_AVX": "1"])
        #expect(RendererOverrides.environment(for: BottleConfig(name: "w", renderer: .dxvk)) == ["MVK_CONFIG_LOG_LEVEL": "1"])
        #expect(RendererOverrides.environment(for: BottleConfig(name: "w", renderer: .wined3d)).isEmpty)
    }

    @Test func rendererEnvIsOverriddenByBottleEnv() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(
            inherited: [:], prefix: "/p", rendererEnv: ["ROSETTA_ADVERTISE_AVX": "1"], bottleEnv: ["ROSETTA_ADVERTISE_AVX": "0"]
        ))
        #expect(result.variables["ROSETTA_ADVERTISE_AVX"] == "0")
        let plain = EnvironmentBuilder.build(EnvironmentLayers(inherited: [:], prefix: "/p", rendererEnv: ["ROSETTA_ADVERTISE_AVX": "1"]))
        #expect(plain.variables["ROSETTA_ADVERTISE_AVX"] == "1")
    }

    @Test func resolveRejectsD3DMetalOnWineHQ() throws {
        let home = try Self.homeWithRuntimes()
        let manager = BottleManager(paths: home.paths, runner: FakeProcessRunner())
        let bad = BottleConfig(name: "w", runtime: nil, renderer: .d3dmetal)
        #expect(throws: TequilaError.self) { try manager.resolve(bad, inherited: [:]) }
        let good = BottleConfig(name: "g", runtime: "gptk-3.0-3", renderer: .d3dmetal)
        let resolved = try manager.resolve(good, inherited: [:])
        #expect(resolved.wine.lastPathComponent == "wine64")
        #expect(resolved.environment.variables["ROSETTA_ADVERTISE_AVX"] == "1")
    }

    @Test func runtimeChangeAcrossFamiliesNeedsNewBottle() throws {
        let home = try Self.homeWithRuntimes()
        let store = RuntimeStore(paths: home.paths)
        // 아직 prefix가 없으면 바꿀 수 있다
        let fresh = BottleConfig(name: "fresh", runtime: nil)
        try store.checkRuntimeChange(fresh, to: "gptk-3.0-3")
        // 초기화된 WineHQ prefix를 GPTK로 넘길 수 없다
        try Self.initializePrefix(home, bottle: "jp")
        #expect(throws: TequilaError.self) { try store.checkRuntimeChange(BottleConfig(name: "jp", runtime: nil), to: "gptk-3.0-3") }
        // d3dmetal 보틀은 WineHQ로 못 간다
        #expect(throws: TequilaError.self) {
            try store.checkRuntimeChange(BottleConfig(name: "fresh2", runtime: "gptk-3.0-3", renderer: .d3dmetal), to: nil)
        }
        // 같은 계열끼리는 된다
        try store.checkRuntimeChange(BottleConfig(name: "jp", runtime: "staging-11.23"), to: nil)
    }

    @Test func switchToD3DMetalNeedsGPTKRuntime() throws {
        let home = try Self.homeWithRuntimes()
        let bottles = BottleStore(paths: home.paths)
        try bottles.save(BottleConfig(name: "w", runtime: nil))
        try bottles.save(BottleConfig(name: "g", runtime: "gptk-3.0-3"))
        try Self.initializePrefix(home, bottle: "w")
        try Self.initializePrefix(home, bottle: "g")
        let renderer = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        #expect(throws: TequilaError.self) { try renderer.switchRenderer(bottle: "w", to: .d3dmetal) }
        let config = try renderer.switchRenderer(bottle: "g", to: .d3dmetal)
        #expect(config.renderer == .d3dmetal)
        #expect(try bottles.load("g").renderer == .d3dmetal)
    }

    @Test func createRejectsD3DMetalBeforeMakingBottle() throws {
        let home = try Self.homeWithRuntimes()
        let ops = BottleOperations(paths: home.paths, runner: FakeProcessRunner())
        #expect(throws: TequilaError.self) {
            try ops.create(name: "w", runtime: nil, locale: nil, renderer: .d3dmetal)
        }
        #expect(!FileOps.exists(home.paths.bottleDir("w")))
    }

    @Test func d3dMetalVersionFromBundle() throws {
        let home = try TempHome()
        let bundle = home.paths.home.appendingPathComponent("Game Porting Toolkit.app")
        let resources = bundle.appendingPathComponent("Contents/Resources/wine/lib/external/D3DMetal.framework/Versions/A/Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString": "3.0"], format: .xml, options: 0)
        try plist.write(to: resources.appendingPathComponent("Info.plist"))
        #expect(RuntimeManager.d3dMetalVersion(in: bundle) == "3.0")
        #expect(RuntimeManager.d3dMetalVersion(in: home.paths.home) == nil)
    }
}
