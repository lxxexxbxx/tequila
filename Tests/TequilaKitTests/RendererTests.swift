import Foundation
import Testing
@testable import TequilaKit

@Suite("RendererManager")
struct RendererManagerTests {
    /// 런타임(번들 포함), 보틀(prefix 포함), 받아 둔 DXVK 컴포넌트가 있는 임시 TEQUILA_HOME
    static func makeHome(withMoltenVK: Bool = true) throws -> TempHome {
        let home = try WineLauncherTests.makeHome()
        let fm = FileManager.default
        let lib = home.paths.runtimeDir("staging-11.23").appendingPathComponent("Wine Staging.app/Contents/Resources/wine/lib")
        try fm.createDirectory(at: lib, withIntermediateDirectories: true)
        if withMoltenVK { try Data("mvk".utf8).write(to: lib.appendingPathComponent("libMoltenVK.dylib")) }

        let windows = home.paths.prefixDir("jp").appendingPathComponent("drive_c/windows")
        for dir in ["system32", "syswow64"] {
            try fm.createDirectory(at: windows.appendingPathComponent(dir), withIntermediateDirectories: true)
            for dll in ["d3d11.dll", "d3d10core.dll"] {
                try Data("original-\(dir)-\(dll)".utf8).write(to: windows.appendingPathComponent("\(dir)/\(dll)"))
            }
        }

        let comp = home.paths.dxvkDir("1.10.3")
        for arch in ["x64", "x32"] {
            try fm.createDirectory(at: comp.appendingPathComponent(arch), withIntermediateDirectories: true)
            for dll in ["d3d11.dll", "d3d10core.dll"] {
                try Data("dxvk-\(arch)-\(dll)-longer".utf8).write(to: comp.appendingPathComponent("\(arch)/\(dll)"))
            }
        }
        let component = DXVKComponent(
            version: "1.10.3", tag: "v1.10.3", assetURL: "https://example.invalid/dxvk.tar.gz", sha256: "x",
            installedAt: Date(), x64: ["d3d10core.dll", "d3d11.dll"], x32: ["d3d10core.dll", "d3d11.dll"]
        )
        try JSONFile.write(component, to: comp.appendingPathComponent("component.json"))
        return home
    }

    static func read(_ home: TempHome, _ rel: String) throws -> String {
        try String(contentsOf: home.paths.prefixDir("jp").appendingPathComponent(rel), encoding: .utf8)
    }

    final class Events: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [RendererEvent] = []
        func add(_ e: RendererEvent) { lock.lock(); items.append(e); lock.unlock() }
        var copied: Int { items.filter { if case .copied = $0 { return true }; return false }.count }
        var backedUp: Int { items.filter { if case .backedUp = $0 { return true }; return false }.count }
        var overridesOnly: Bool { items.contains { if case .overridesOnly = $0 { return true }; return false } }
    }

    @Test func switchingToDxvkBacksUpAndCopiesDlls() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        let events = Events()
        let config = try manager.switchRenderer(bottle: "jp", to: .dxvk, events: events.add)

        #expect(config.renderer == .dxvk)
        #expect(config.rendererDlls == ["d3d10core", "d3d11"])
        #expect(config.dxvkVersion == "1.10.3")
        #expect(events.copied == 4 && events.backedUp == 4)
        #expect(try Self.read(home, "drive_c/windows/system32/d3d11.dll") == "dxvk-x64-d3d11.dll-longer")
        #expect(try Self.read(home, "drive_c/windows/syswow64/d3d11.dll") == "dxvk-x32-d3d11.dll-longer")
        #expect(try Self.read(home, ".bottle-backup/system32/d3d11.dll") == "original-system32-d3d11.dll")
        #expect(RendererOverrides.overrides(for: try BottleStore(paths: home.paths).load("jp")) == ["d3d10core": "n,b", "d3d11": "n,b"])
    }

    @Test func secondSwitchOnlyChangesOverridesAndKeepsFirstBackup() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.switchRenderer(bottle: "jp", to: .dxvk)
        try manager.switchRenderer(bottle: "jp", to: .wined3d)
        let events = Events()
        try manager.switchRenderer(bottle: "jp", to: .dxvk, events: events.add)
        #expect(events.overridesOnly)
        #expect(events.copied == 0)

        // 강제 복사해도 백업은 처음 원본 그대로
        let forced = Events()
        try manager.switchRenderer(bottle: "jp", to: .dxvk, forceCopy: true, events: forced.add)
        #expect(forced.copied == 4 && forced.backedUp == 0)
        #expect(try Self.read(home, ".bottle-backup/system32/d3d11.dll") == "original-system32-d3d11.dll")
    }

    @Test func wined3dKeepsFilesButSetsBuiltin() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.switchRenderer(bottle: "jp", to: .dxvk)
        let config = try manager.switchRenderer(bottle: "jp", to: .wined3d)
        #expect(config.rendererDlls == ["d3d10core", "d3d11"])
        #expect(RendererOverrides.overrides(for: config) == ["d3d10core": "b", "d3d11": "b"])
        #expect(try Self.read(home, "drive_c/windows/system32/d3d11.dll") == "dxvk-x64-d3d11.dll-longer")
    }

    @Test func restoreBringsBackOriginals() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.switchRenderer(bottle: "jp", to: .dxvk)
        let config = try manager.switchRenderer(bottle: "jp", to: .wined3d, restore: true)
        #expect(config.rendererDlls == nil && config.dxvkVersion == nil)
        #expect(try Self.read(home, "drive_c/windows/system32/d3d11.dll") == "original-system32-d3d11.dll")
        #expect(try Self.read(home, "drive_c/windows/syswow64/d3d10core.dll") == "original-syswow64-d3d10core.dll")
        // 다시 dxvk로 가면 다시 복사한다
        let events = Events()
        try manager.switchRenderer(bottle: "jp", to: .dxvk, events: events.add)
        #expect(events.copied == 4)
    }

    @Test func refusesWithoutMoltenVK() throws {
        let home = try Self.makeHome(withMoltenVK: false)
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        #expect(throws: TequilaError.environment("이 런타임(staging-11.23)은 Vulkan(MoltenVK)을 포함하지 않아 DXVK를 쓸 수 없다")) {
            try manager.switchRenderer(bottle: "jp", to: .dxvk)
        }
        #expect(try BottleStore(paths: home.paths).load("jp").renderer == .wined3d)
    }

    @Test func restoreOnlyWithWined3d() throws {
        let home = try Self.makeHome()
        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        #expect(throws: TequilaError.self) { try manager.switchRenderer(bottle: "jp", to: .dxvk, restore: true) }
    }

    @Test func fileWithoutOriginalIsMarkedAndRemovedOnRestore() throws {
        let home = try Self.makeHome()
        // 1.10.3에 원본이 없는 d3d8을 더한다 (Wine 11 prefix의 system32에는 d3d8.dll이 없다)
        let comp = home.paths.dxvkDir("1.10.3")
        try Data("dxvk-x64-d3d8".utf8).write(to: comp.appendingPathComponent("x64/d3d8.dll"))
        var component = try JSONFile.read(DXVKComponent.self, from: comp.appendingPathComponent("component.json"))
        component.x64.append("d3d8.dll")
        try JSONFile.write(component, to: comp.appendingPathComponent("component.json"))

        let manager = RendererManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.switchRenderer(bottle: "jp", to: .dxvk)
        // 다시 복사해도 우리가 넣은 d3d8을 원본으로 백업하지 않는다
        try manager.switchRenderer(bottle: "jp", to: .dxvk, forceCopy: true)
        let backup = home.paths.prefixDir("jp").appendingPathComponent(".bottle-backup/system32")
        #expect(!FileOps.exists(backup.appendingPathComponent("d3d8.dll")))
        #expect(FileOps.exists(backup.appendingPathComponent("d3d8.dll.absent")))

        try manager.switchRenderer(bottle: "jp", to: .wined3d, restore: true)
        #expect(!FileOps.exists(home.paths.prefixDir("jp").appendingPathComponent("drive_c/windows/system32/d3d8.dll")))
        #expect(try Self.read(home, "drive_c/windows/system32/d3d11.dll") == "original-system32-d3d11.dll")
    }
}

@Suite("기본 DXVK 버전")
struct DefaultDXVKVersionTests {
    static let tahoe = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
    static let sonoma = OperatingSystemVersion(majorVersion: 14, minorVersion: 6, patchVersion: 0)

    @Test("새 기기(macOS 26 이상, Vulkan 로더 있음, 받아 둔 DXVK 없음)는 3.2를 받는다")
    func freshMacGetsKosmicKrispDXVK() {
        #expect(RendererManager.defaultDXVKVersion(installed: [], hasVulkanLoader: true, macOSVersion: Self.tahoe) == "3.2")
    }

    @Test("받아 둔 DXVK가 있으면 예전처럼 그 최신을 쓴다")
    func installedWins() {
        #expect(RendererManager.defaultDXVKVersion(installed: ["1.10.3-20230507-repack"], hasVulkanLoader: true, macOSVersion: Self.tahoe) == nil)
    }

    @Test("macOS 26 미만이거나 런타임에 Vulkan 로더가 없으면 검증한 1.10 계열")
    func olderMacOrNoLoaderKeepsMoltenVK() {
        #expect(RendererManager.defaultDXVKVersion(installed: [], hasVulkanLoader: true, macOSVersion: Self.sonoma) == "1.10.3-20230507-repack")
        #expect(RendererManager.defaultDXVKVersion(installed: [], hasVulkanLoader: false, macOSVersion: Self.tahoe) == "1.10.3-20230507-repack")
    }
}
