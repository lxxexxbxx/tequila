import Foundation
import Testing
@testable import TequilaKit

@Suite("앱 폴더의 MSVC 런타임")
struct AppLocalRuntimeTests {
    @Test func detectsRuntimeDllsCaseInsensitively() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("game", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for name in ["VCRUNTIME140.dll", "msvcp140.dll", "concrt140.DLL", "d3d11.dll", "vcruntime140.txt"] {
            try Data().write(to: dir.appendingPathComponent(name))
        }
        #expect(AppLocalRuntime.overrides(inDirectory: dir) == ["vcruntime140": "n,b", "msvcp140": "n,b", "concrt140": "n,b"])
        #expect(AppLocalRuntime.overrides(inDirectory: dir.appendingPathComponent("missing")).isEmpty)
    }

    @Test func mapsWindowsPathsIntoDriveC() throws {
        let prefix = URL(fileURLWithPath: "/p/prefix")
        let target = try ExecutableTarget.classify(#"C:\ProgramData\Smilegate\STOVE\LauncherSetup.exe"#, currentDirectory: "/", homeDirectory: "/h")
        #expect(AppLocalRuntime.directory(of: target, prefix: prefix)?.path == "/p/prefix/drive_c/ProgramData/Smilegate/STOVE")
    }

    @Test func launcherAddsOverridesForExeFolder() throws {
        let home = try WineLauncherTests.makeHome()
        let dir = home.url.appendingPathComponent("Setup", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data().write(to: dir.appendingPathComponent("LauncherSetup.exe"))
        try Data().write(to: dir.appendingPathComponent("vcruntime140_1.dll"))

        let prepared = try WineLauncher(paths: home.paths, runner: FakeProcessRunner()).prepare(LaunchOptions(
            bottle: "jp", command: .executable(dir.appendingPathComponent("LauncherSetup.exe").path), inherited: [:]
        ))
        #expect(prepared.request.environment?["WINEDLLOVERRIDES"]?.contains("vcruntime140_1=n,b") == true)
        #expect(prepared.notes.count == 1)
    }
}

@Suite("Mesa (zink)")
struct MesaTests {
    /// 받아 둔 Mesa 26.3.1과 KosmicKrisp가 있는 홈
    static func makeHome() throws -> TempHome {
        let home = try KosmicKrispTests.makeHome()
        let dir = home.paths.mesaDir("26.3.1")
        for slot in MesaComponent.slots {
            try FileManager.default.createDirectory(at: dir.appendingPathComponent(slot.archDir), withIntermediateDirectories: true)
            for file in MesaComponent.files {
                try Data("mesa-\(slot.archDir)-\(file)".utf8).write(to: dir.appendingPathComponent("\(slot.archDir)/\(file)"))
            }
        }
        try JSONFile.write(
            MesaComponent(version: "26.3.1", assetURL: "https://example.invalid/mesa.7z", sha256: "m", installedAt: Date()),
            to: dir.appendingPathComponent("component.json")
        )
        return home
    }

    @Test func enableCopiesBacksUpAndSetsEnvironment() throws {
        let home = try Self.makeHome()
        let system32 = home.paths.prefixDir("jp").appendingPathComponent("drive_c/windows/system32")
        try Data("wine-opengl32".utf8).write(to: system32.appendingPathComponent("opengl32.dll"))

        let manager = MesaManager(paths: home.paths, runner: FakeProcessRunner())
        let config = try manager.enable(bottle: "jp")
        #expect(config.mesaVersion == "26.3.1")
        #expect(try String(contentsOf: system32.appendingPathComponent("opengl32.dll"), encoding: .utf8) == "mesa-x64-opengl32.dll")
        #expect(FileOps.exists(home.paths.prefixDir("jp").appendingPathComponent("drive_c/windows/syswow64/libgallium_wgl.dll")))

        // wined3d 보틀이어도 zink가 쓸 KosmicKrisp를 Vulkan 드라이버로 넣는다
        let resolved = try BottleManager(paths: home.paths, runner: FakeProcessRunner()).resolve(config, inherited: [:])
        let env = resolved.environment.variables
        #expect(env["GALLIUM_DRIVER"] == "zink")
        #expect(env["MESA_GL_VERSION_OVERRIDE"] == "4.5COMPAT")
        #expect(env["VK_DRIVER_FILES"] == home.paths.kosmicKrispICD("20261128_1").path)
        #expect(env["WINEDLLOVERRIDES"]?.contains("opengl32=n,b") == true)
        #expect(resolved.environment.loggedVariables.contains { $0.key == "GALLIUM_DRIVER" })

        // 끄면 원본으로, 원래 없던 파일은 뺀다
        let off = try manager.disable(bottle: "jp")
        #expect(off.mesaVersion == nil)
        #expect(try String(contentsOf: system32.appendingPathComponent("opengl32.dll"), encoding: .utf8) == "wine-opengl32")
        #expect(!FileOps.exists(system32.appendingPathComponent("libgallium_wgl.dll")))
        let after = try BottleManager(paths: home.paths, runner: FakeProcessRunner()).resolve(off, inherited: [:])
        #expect(after.environment.variables["GALLIUM_DRIVER"] == nil)
    }

    @Test func enableTwiceKeepsFirstOriginal() throws {
        let home = try Self.makeHome()
        let system32 = home.paths.prefixDir("jp").appendingPathComponent("drive_c/windows/system32")
        try Data("wine-opengl32".utf8).write(to: system32.appendingPathComponent("opengl32.dll"))
        let manager = MesaManager(paths: home.paths, runner: FakeProcessRunner())
        try manager.enable(bottle: "jp")
        try manager.enable(bottle: "jp")
        try manager.disable(bottle: "jp")
        #expect(try String(contentsOf: system32.appendingPathComponent("opengl32.dll"), encoding: .utf8) == "wine-opengl32")
    }

    @Test func installExtractsOnlyNeededDllsFromArchive() throws {
        let home = try TempHome()
        let src = home.url.appendingPathComponent("src", isDirectory: true)
        for arch in ["x64", "x86"] {
            try FileManager.default.createDirectory(at: src.appendingPathComponent(arch), withIntermediateDirectories: true)
            for file in MesaComponent.files + ["dxil.dll"] {
                try Data("\(arch)-\(file)".utf8).write(to: src.appendingPathComponent("\(arch)/\(file)"))
            }
        }
        // bsdtar는 형식을 내용으로 판단한다 (실제 배포본은 7z)
        let archive = home.url.appendingPathComponent("mesa3d-26.3.1-release-msvc.7z")
        let tar = Process()
        tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tar.arguments = ["-cf", archive.path, "--format", "7zip", "-C", src.path, "x64", "x86"]
        try tar.run()
        tar.waitUntilExit()
        #expect(tar.terminationStatus == 0)

        let manager = MesaManager(paths: home.paths, runner: LiveProcessRunner(scratchDirectory: home.paths.tmpDir))
        let component = try manager.install(archive: archive, version: "26.3.1", assetURL: "u", sha256: "s")
        #expect(component.version == "26.3.1")
        #expect(manager.installed().map { $0.version } == ["26.3.1"])
        #expect(!FileOps.exists(home.paths.mesaDir("26.3.1").appendingPathComponent("x64/dxil.dll")))
    }

    @Test func picksNewestMsvcRelease() {
        func release(_ tag: String, _ date: String, assets: [String]) -> GitHubRelease {
            GitHubRelease(tagName: tag, name: tag, draft: false, prerelease: false, publishedAt: date,
                          assets: assets.map { GitHubAsset(name: $0, size: 1, browserDownloadURL: "https://x/\($0)") })
        }
        let picked = MesaManager.latest([
            // 이전 계열 수정판이 더 늦게 나와도 버전이 높은 쪽을 고른다
            release("26.2.8", "2026-11-29", assets: ["mesa3d-26.2.8-release-msvc.7z"]),
            release("26.3.1", "2026-11-23", assets: ["mesa3d-26.3.1-release-msvc.7z", "mesa3d-26.3.1-release-mingw.7z"]),
            release("26.3.2", "2026-12-01", assets: ["mesa3d-26.3.2-release-mingw.7z"]),
        ])
        #expect(picked?.0.tagName == "26.3.1")
    }
}

@Suite("크래시 대화상자와 WebView2")
struct BottleHelperTests {
    @Test func parsesShowCrashDialog() {
        let off = "WINE REGISTRY Version 2\n\n[Software\\\\Wine\\\\WineDbg] 1796725628\n#time=1dd86fead8edebc\n\"ShowCrashDialog\"=dword:00000000\n"
        #expect(!CrashDialogSetting.parseShown(userReg: off))
        #expect(CrashDialogSetting.parseShown(userReg: off.replacingOccurrences(of: "00000000", with: "00000001")))
        #expect(CrashDialogSetting.parseShown(userReg: "WINE REGISTRY Version 2\n\n[Software\\\\Wine\\\\WineDbg] 1\n"))
        #expect(CrashDialogSetting.parseShown(userReg: ""))
    }

    @Test func crashDialogUsesRegAdd() throws {
        let home = try WineLauncherTests.makeHome()
        let fake = FakeProcessRunner()
        try CrashDialogSetting(paths: home.paths, runner: fake).set(bottle: "jp", shown: false)
        let req = try #require(fake.requests.first)
        #expect(req.arguments == ["reg", "add", #"HKCU\Software\Wine\WineDbg"#, "/v", "ShowCrashDialog", "/t", "REG_DWORD", "/d", "0", "/f"])
    }

    @Test func findsInstalledWebView2() throws {
        let home = try TempHome()
        let prefix = home.paths.prefixDir("stove")
        #expect(WebView2Installer.installedVersion(prefix: prefix) == nil)
        let app = prefix.appendingPathComponent("drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application")
        for version in ["143.0.3650.80", "SetupMetrics"] {
            try FileManager.default.createDirectory(at: app.appendingPathComponent(version), withIntermediateDirectories: true)
        }
        #expect(WebView2Installer.installedVersion(prefix: prefix) == nil)
        try Data().write(to: app.appendingPathComponent("143.0.3650.80/msedgewebview2.exe"))
        #expect(WebView2Installer.installedVersion(prefix: prefix) == "143.0.3650.80")
    }
}
