import Foundation
import Testing
@testable import TequilaKit

@Suite("DXVK 2.x 이후와 KosmicKrisp")
struct KosmicKrispTests {
    /// RendererManagerTests의 홈에 DXVK 3.2, (선택) Vulkan 로더, 받아 둔 KosmicKrisp를 더한다
    static func makeHome(loader: Bool = true, driver: Bool = true) throws -> TempHome {
        let home = try RendererManagerTests.makeHome()
        let fm = FileManager.default
        let lib = home.paths.runtimeDir("staging-11.23").appendingPathComponent("Wine Staging.app/Contents/Resources/wine/lib")
        if loader { try Data("loader".utf8).write(to: lib.appendingPathComponent("libvulkan.1.dylib")) }

        let comp = home.paths.dxvkDir("3.2")
        for arch in ["x64", "x32"] {
            try fm.createDirectory(at: comp.appendingPathComponent(arch), withIntermediateDirectories: true)
            for dll in ["d3d11.dll", "dxgi.dll"] {
                try Data("dxvk32-\(arch)-\(dll)".utf8).write(to: comp.appendingPathComponent("\(arch)/\(dll)"))
            }
        }
        try JSONFile.write(
            DXVKComponent(version: "3.2", tag: "v3.2", assetURL: "https://example.invalid/dxvk-v3.2.tar.gz", sha256: "y",
                          installedAt: Date(), x64: ["d3d11.dll", "dxgi.dll"], x32: ["d3d11.dll", "dxgi.dll"]),
            to: comp.appendingPathComponent("component.json")
        )

        if driver {
            let dir = home.paths.kosmicKrispDir("20261128_1")
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: dir.appendingPathComponent(KosmicKrispComponent.icdFileName))
            try Data("kk".utf8).write(to: dir.appendingPathComponent(KosmicKrispComponent.libraryName))
            try JSONFile.write(
                KosmicKrispComponent(version: "20261128_1", assetURL: "https://example.invalid/kk.zip", sha256: "z", installedAt: Date()),
                to: dir.appendingPathComponent("component.json")
            )
        }
        return home
    }

    @Test func onlyDXVK2AndLaterNeedKosmicKrisp() {
        func component(_ version: String) -> DXVKComponent {
            DXVKComponent(version: version, tag: "v\(version)", assetURL: "", sha256: "", installedAt: Date(), x64: [], x32: [])
        }
        #expect(!component("1.10.3-20230507-repack").needsKosmicKrisp)
        #expect(!component("1.10.3").needsKosmicKrisp)
        #expect(component("2.7.1").needsKosmicKrisp)
        #expect(component("3.2").needsKosmicKrisp)
    }

    @Test func dxvk3UsesKosmicKrispThroughVulkanLoader() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        let config = try manager.switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "3.2")
        #expect(config.dxvkVersion == "3.2")
        #expect(config.kosmicKrispVersion == "20261128_1")
        #expect(try BottleStore(paths: home.paths).load("jp").kosmicKrispVersion == "20261128_1")

        let resolved = try BottleManager(paths: home.paths, runner: FakeProcessRunner()).resolve(config, inherited: [:])
        #expect(resolved.environment.variables["VK_DRIVER_FILES"] == home.paths.kosmicKrispICD("20261128_1").path)
        // MoltenVK를 안 쓰니 MoltenVK 설정도 넣지 않는다
        #expect(resolved.environment.variables["MVK_CONFIG_LOG_LEVEL"] == nil)
        #expect(resolved.environment.variables["WINEDLLOVERRIDES"]?.contains("dxgi=n,b") == true)
    }

    @Test func dxvk1KeepsMoltenVKAndForgetsKosmicKrisp() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "3.2")
        let config = try manager.switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "1.10.3")
        #expect(config.kosmicKrispVersion == nil)
        let env = RendererOverrides.environment(for: config, paths: home.paths)
        #expect(env == ["MVK_CONFIG_LOG_LEVEL": "1"])
    }

    @Test func restoreForgetsKosmicKrisp() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "3.2")
        let config = try manager.switchRenderer(bottle: "jp", to: .wined3d, restore: true)
        #expect(config.kosmicKrispVersion == nil && config.dxvkVersion == nil)
        #expect(RendererOverrides.environment(for: config, paths: home.paths).isEmpty)
    }

    @Test func refusesWithoutVulkanLoader() throws {
        let home = try Self.makeHome(loader: false)
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        #expect(throws: TequilaError.self) { try manager.switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "3.2") }
        #expect(try BottleStore(paths: home.paths).load("jp").renderer == .wined3d)
    }

    @Test func resolveFailsClearlyWhenDriverWasRemoved() throws {
        let home = try Self.makeHome()
        let config = try RendererManager(paths: home.paths, runner: FakeProcessRunner()).switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "3.2")
        try FileManager.default.removeItem(at: home.paths.kosmicKrispDir("20261128_1"))
        #expect(throws: TequilaError.self) {
            try BottleManager(paths: home.paths, runner: FakeProcessRunner()).resolve(config, inherited: [:])
        }
    }

    /// 받아 둔 3.2-gplasync 컴포넌트를 더한다
    static func addGPLAsync(_ home: TempHome) throws {
        let comp = home.paths.dxvkDir("3.2-gplasync")
        for arch in ["x64", "x32"] {
            try FileManager.default.createDirectory(at: comp.appendingPathComponent(arch), withIntermediateDirectories: true)
            for dll in ["d3d11.dll", "dxgi.dll"] {
                try Data("gplasync-\(arch)-\(dll)-x".utf8).write(to: comp.appendingPathComponent("\(arch)/\(dll)"))
            }
        }
        try JSONFile.write(
            DXVKComponent(version: "3.2-gplasync", tag: "v3.2", assetURL: "https://example.invalid/dxvk-v3.2-gplasync.tar.gz", sha256: "g",
                          installedAt: Date(), x64: ["d3d11.dll", "dxgi.dll"], x32: ["d3d11.dll", "dxgi.dll"]),
            to: comp.appendingPathComponent("component.json")
        )
    }

    @Test func gplasyncTurnsOnAsyncWithKosmicKrisp() throws {
        let home = try Self.makeHome()
        try Self.addGPLAsync(home)
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        let config = try manager.switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "3.2-gplasync")
        #expect(config.dxvkVersion == "3.2-gplasync" && config.kosmicKrispVersion == "20261128_1")
        #expect(try Self.readPrefix(home, "drive_c/windows/system32/dxgi.dll") == "gplasync-x64-dxgi.dll-x")
        let env = RendererOverrides.environment(for: config, paths: home.paths)
        #expect(env == ["DXVK_ASYNC": "1", "VK_DRIVER_FILES": home.paths.kosmicKrispICD("20261128_1").path])

        // 기본판으로 돌아가면 DXVK_ASYNC를 끈다
        let plain = try manager.switchRenderer(bottle: "jp", to: .dxvk, dxvkVersion: "3.2")
        #expect(RendererOverrides.environment(for: plain, paths: home.paths)["DXVK_ASYNC"] == nil)
        #expect(try Self.readPrefix(home, "drive_c/windows/system32/dxgi.dll") == "dxvk32-x64-dxgi.dll")
    }

    @Test func versionNotGivenPrefersPlainBuild() throws {
        let home = try Self.makeHome()
        try Self.addGPLAsync(home)
        let installed = RendererManager(paths: home.paths, runner: FakeProcessRunner()).installedDXVK().map(\.version)
        #expect(installed.prefix(2) == ["3.2", "3.2-gplasync"])
        #expect(DXVKComponent.isGPLAsync("3.2-gplasync") && !DXVKComponent.isGPLAsync("3.2"))
    }

    static func readPrefix(_ home: TempHome, _ rel: String) throws -> String {
        try String(contentsOf: home.paths.prefixDir("jp").appendingPathComponent(rel), encoding: .utf8)
    }

    @Test func installedListSkipsBrokenComponents() throws {
        let home = try Self.makeHome()
        let broken = home.paths.kosmicKrispDir("20270101_1")
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try JSONFile.write(
            KosmicKrispComponent(version: "20270101_1", assetURL: "", sha256: "", installedAt: Date()),
            to: broken.appendingPathComponent("component.json")
        )
        // ICD가 없는 새 버전은 건너뛰고 쓸 수 있는 것을 고른다
        let manager = KosmicKrispManager(paths: home.paths, runner: FakeProcessRunner())
        #expect(manager.installed().map(\.version) == ["20261128_1"])
    }

    @Test func latestReleaseIsTheLastPublished() {
        func release(_ tag: String, _ date: String, asset: Bool = true, prerelease: Bool = false) -> GitHubRelease {
            GitHubRelease(tagName: tag, prerelease: prerelease, publishedAt: date,
                          assets: asset ? [GitHubAsset(name: KosmicKrispManager.assetName, size: 1, browserDownloadURL: "x")] : [])
        }
        let list = [
            release("20261128", "2026-12-01T10:00:00Z"),
            release("20261128_1", "2026-12-04T16:11:13Z"),
            release("20261201", "2026-12-05T00:00:00Z", asset: false),
            release("20261202", "2026-12-06T00:00:00Z", prerelease: true),
            release("20261020", "2026-10-21T00:00:00Z"),
        ]
        #expect(KosmicKrispManager.latest(list)?.tagName == "20261128_1")
        #expect(KosmicKrispManager.latest([]) == nil)
    }

    @Test func configKeepsDriverVersionAndReadsOldFiles() throws {
        let config = BottleConfig(name: "s", renderer: .dxvk, dxvkVersion: "3.2", kosmicKrispVersion: "20261128_1")
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(BottleConfig.self, from: data).kosmicKrispVersion == "20261128_1")
        let old = #"{"name":"old","renderer":"dxvk","dxvkVersion":"1.10.3"}"#
        #expect(try JSONDecoder().decode(BottleConfig.self, from: Data(old.utf8)).kosmicKrispVersion == nil)
    }
}
