import Foundation
import Testing
@testable import TequilaKit

@Suite("EnvironmentBuilder")
struct EnvironmentBuilderTests {
    let inherited = ["PATH": "/usr/bin", "HOME": "/Users/me", "WINEPREFIX": "/old", "WINEDEBUG": "+all", "WINEESYNC": "1", "LANG": "ko_KR.UTF-8"]

    @Test func removesInheritedWineVariablesAndSetsDefaults() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(inherited: inherited, prefix: "/b/jp/prefix"))
        #expect(result.variables["WINEPREFIX"] == "/b/jp/prefix")
        #expect(result.variables["WINEDEBUG"] == "-all")
        #expect(result.variables["WINEESYNC"] == nil)
        #expect(result.variables["PATH"] == "/usr/bin")
        #expect(result.variables["LANG"] == "ko_KR.UTF-8")
        #expect(result.variables["WINEDLLOVERRIDES"] == nil)
        #expect(result.removedInherited == ["WINEDEBUG", "WINEESYNC", "WINEPREFIX"])
        #expect(result.warnings.isEmpty)
    }

    @Test func localeSetsLangAndLcAll() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(inherited: inherited, prefix: "/p", locale: "ja_JP.UTF-8"))
        #expect(result.variables["LANG"] == "ja_JP.UTF-8")
        #expect(result.variables["LC_ALL"] == "ja_JP.UTF-8")
    }

    @Test func nilLocaleKeepsInherited() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(inherited: inherited, prefix: "/p", locale: nil))
        #expect(result.variables["LANG"] == "ko_KR.UTF-8")
        #expect(result.variables["LC_ALL"] == nil)
    }

    @Test func debugFlagSetsVerboseWinedebug() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(inherited: inherited, prefix: "/p", debug: true))
        #expect(result.variables["WINEDEBUG"] == "err+all,warn+module")
    }

    @Test func cliEnvWinsOverDebugFlag() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(inherited: inherited, prefix: "/p", cliEnv: ["WINEDEBUG": "+loaddll"], debug: true))
        #expect(result.variables["WINEDEBUG"] == "+loaddll")
    }

    @Test func laterStagesOverrideEarlierOnes() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(
            inherited: inherited,
            prefix: "/p",
            locale: "ja_JP.UTF-8",
            bottleEnv: ["LC_ALL": "C", "FOO": "bottle", "BAR": "bottle"],
            gameEnv: ["FOO": "game", "WINEDEBUG": "+relay"],
            cliEnv: ["BAR": "cli"]
        ))
        #expect(result.variables["LANG"] == "ja_JP.UTF-8")
        #expect(result.variables["LC_ALL"] == "C") // 보틀 env가 로케일을 덮어씀
        #expect(result.variables["FOO"] == "game")
        #expect(result.variables["BAR"] == "cli")
        #expect(result.variables["WINEDEBUG"] == "+relay")
    }

    @Test func mergesDllOverridesInOrder() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(
            inherited: [:],
            prefix: "/p",
            rendererDllOverrides: ["d3d11": "n,b", "dxgi": "n,b"],
            bottleDllOverrides: ["d3d11": "b", "xinput1_3": "n"],
            gameDllOverrides: ["dxgi": "", "XInput1_3.dll": "b"]
        ))
        #expect(result.variables["WINEDLLOVERRIDES"] == "d3d11=b;dxgi=;xinput1_3=b")
    }

    @Test func explicitWinedllOverridesMergeWithSettings() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(
            inherited: [:],
            prefix: "/p",
            rendererDllOverrides: ["d3d11": "n,b"],
            bottleEnv: ["WINEDLLOVERRIDES": "mscoree="]
        ))
        #expect(result.variables["WINEDLLOVERRIDES"] == "d3d11=n,b;mscoree=")
        #expect(result.warnings.isEmpty)

        // --env가 같은 DLL은 덮어쓰고 나머지 설정은 남긴다
        let cli = EnvironmentBuilder.build(EnvironmentLayers(
            inherited: [:], prefix: "/p",
            rendererDllOverrides: ["d3d11": "n,b", "dxgi": "n,b"],
            bottleDllOverrides: ["vcruntime140": "n,b"],
            cliEnv: ["WINEDLLOVERRIDES": "x,D3D11.dll=b"]
        ))
        #expect(cli.variables["WINEDLLOVERRIDES"] == "d3d11=b;dxgi=n,b;vcruntime140=n,b;x=b")
    }

    @Test func appLocalRuntimeOverridesYieldToBottle() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(
            inherited: [:], prefix: "/p",
            appLocalDllOverrides: ["vcruntime140": "n,b", "msvcp140": "n,b"],
            bottleDllOverrides: ["msvcp140": "b"]
        ))
        #expect(result.variables["WINEDLLOVERRIDES"] == "msvcp140=b;vcruntime140=n,b")
    }

    @Test func parsesWineOverrideSyntax() {
        #expect(DllOverrides.parse("d3d11,dxgi=n,b;mscoree=;bad;=n") == ["d3d11": "n,b", "dxgi": "n,b", "mscoree": ""])
    }

    @Test func loggedVariablesAreFiltered() {
        let result = EnvironmentBuilder.build(EnvironmentLayers(inherited: inherited, prefix: "/p", locale: "ja_JP.UTF-8"))
        #expect(result.loggedVariables.map(\.key) == ["LANG", "LC_ALL", "WINEDEBUG", "WINEPREFIX"])
    }

    @Test func rendererVariablesAreLogged() {
        let layers = EnvironmentLayers(
            inherited: ["HOME": "/h", "GITHUB_TOKEN": "secret"], prefix: "/p",
            rendererEnv: ["DXVK_ASYNC": "1", "VK_DRIVER_FILES": "/kk/icd.json", "MVK_CONFIG_LOG_LEVEL": "1"]
        )
        let keys = EnvironmentBuilder.build(layers).loggedVariables.map(\.key)
        #expect(keys == ["DXVK_ASYNC", "MVK_CONFIG_LOG_LEVEL", "VK_DRIVER_FILES", "WINEDEBUG", "WINEPREFIX"])
    }
}

@Suite("WINEDLLOVERRIDES 직렬화")
struct DllOverridesTests {
    @Test func sortsByNameAndDoesNotGroupModes() {
        #expect(DllOverrides.serialize(["dxgi": "n,b", "d3d11": "n,b", "d3d10core": "n,b"]) == "d3d10core=n,b;d3d11=n,b;dxgi=n,b")
    }

    @Test func emptyModeDisablesDll() {
        #expect(DllOverrides.serialize(["mshtml": "", "mscoree": ""]) == "mscoree=;mshtml=")
    }

    @Test func emptyDictionarySerializesToEmptyString() {
        #expect(DllOverrides.serialize([:]) == "")
    }

    @Test func mergeNormalizesNamesAndLaterWins() {
        let merged = DllOverrides.merge([["D3D9.dll": "n"], ["d3d9": "b"], [" d3d9 ": "n, b"]])
        #expect(merged == ["d3d9": "n,b"])
    }

    @Test func parsesCliAssignments() throws {
        #expect(try DllOverrides.parseAssignment("d3d11=n,b") == ("d3d11", "n,b"))
        #expect(try DllOverrides.parseAssignment("mscoree=") == ("mscoree", ""))
        #expect(try DllOverrides.parseAssignment("DXGI.DLL=b") == ("dxgi", "b"))
        #expect(throws: TequilaError.self) { try DllOverrides.parseAssignment("d3d11") }
        #expect(throws: TequilaError.self) { try DllOverrides.parseAssignment("d3d11=native") }
    }

    @Test func rendererOverrides() {
        var config = BottleConfig(name: "jp", renderer: .dxvk, rendererDlls: ["d3d11", "dxgi"])
        #expect(RendererOverrides.overrides(for: config) == ["d3d11": "n,b", "dxgi": "n,b"])
        config.renderer = .wined3d
        #expect(RendererOverrides.overrides(for: config) == ["d3d11": "b", "dxgi": "b"])
        config.rendererDlls = nil
        #expect(RendererOverrides.overrides(for: config).isEmpty)
    }
}

@Suite("exe 경로 분류")
struct ExecutableTargetTests {
    let exists: (String) -> Bool = { _ in true }

    @Test func macRelativePathBecomesAbsolute() throws {
        let t = try ExecutableTarget.classify("Games/rpg/Game.exe", currentDirectory: "/Users/me", fileExists: exists)
        #expect(t.location == .mac("/Users/me/Games/rpg/Game.exe"))
        #expect(t.kind == .program)
        #expect(t.macDirectory == "/Users/me/Games/rpg")
        #expect(t.wineArguments(extra: ["-x"]) == ["/Users/me/Games/rpg/Game.exe", "-x"])
        #expect(t.baseName == "Game")
    }

    @Test func macPathIsStandardized() throws {
        let t = try ExecutableTarget.classify("/a/b/../c/./My Game.exe", currentDirectory: "/", fileExists: exists)
        #expect(t.path == "/a/c/My Game.exe")
    }

    @Test func missingMacFileIsUserError() {
        do {
            _ = try ExecutableTarget.classify("nope.exe", currentDirectory: "/tmp", fileExists: { _ in false })
            Issue.record("오류가 나야 함")
        } catch let e as TequilaError {
            #expect(e.exitCode == 1)
        } catch {
            Issue.record("\(error)")
        }
    }

    @Test func windowsPathIsPassedThrough() throws {
        let t = try ExecutableTarget.classify("C:\\windows\\notepad.exe", currentDirectory: "/", fileExists: { _ in false })
        #expect(t.location == .windows("C:\\windows\\notepad.exe"))
        #expect(t.windowsDirectory == "C:\\windows")
        #expect(t.fileName == "notepad.exe")
        #expect(t.wineArguments() == ["C:\\windows\\notepad.exe"])
        let root = try ExecutableTarget.classify("d:/setup.exe", currentDirectory: "/", fileExists: { _ in false })
        #expect(root.windowsDirectory == "d:\\")
    }

    @Test func msiUsesMsiexec() throws {
        let t = try ExecutableTarget.classify("/x/Setup.MSI", currentDirectory: "/", fileExists: exists)
        #expect(t.kind == .installer)
        #expect(t.wineArguments() == ["msiexec", "/i", "/x/Setup.MSI"])
    }

    @Test func batUsesCmd() throws {
        let t = try ExecutableTarget.classify("C:\\game\\run.bat", currentDirectory: "/", fileExists: exists)
        #expect(t.kind == .batch)
        #expect(t.wineArguments(extra: ["a"]) == ["cmd", "/c", "C:\\game\\run.bat", "a"])
    }

    @Test(arguments: ["C:\\a.exe", "c:/a.exe", "Z:\\x"])
    func detectsWindowsPaths(_ s: String) {
        #expect(ExecutableTarget.isWindowsPath(s))
    }

    @Test(arguments: ["/C:/a.exe", "C:", "CD:\\a", "1:\\a", "a.exe"])
    func rejectsNonWindowsPaths(_ s: String) {
        #expect(!ExecutableTarget.isWindowsPath(s))
    }
}

@Suite("로그")
struct LogWriterTests {
    @Test func recognizesManagedNames() {
        #expect(LogWriter.isManagedLogName("20261206-120000-Game.log"))
        #expect(LogWriter.isManagedLogName("20261206-120000-Game-2.log"))
        #expect(!LogWriter.isManagedLogName("notes.log"))
        #expect(!LogWriter.isManagedLogName("20261206-120000-Game.txt"))
        #expect(!LogWriter.isManagedLogName("2026120-6120000-x.log"))
    }

    @Test func prunesFrom21stAndKeepsOtherFiles() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("logs")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var names: [String] = []
        for i in 0..<25 {
            let name = String(format: "202612%02d-120000-game.log", i + 1)
            names.append(name)
            try Data().write(to: dir.appendingPathComponent(name))
        }
        try Data().write(to: dir.appendingPathComponent("memo.txt"))
        try Data().write(to: dir.appendingPathComponent("user.log"))

        let removed = LogWriter.prune(dir)
        #expect(removed.map(\.lastPathComponent).sorted() == Array(names.prefix(5)))
        let left = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(left.count == 22)
        #expect(left.contains("memo.txt") && left.contains("user.log"))
        #expect(left.contains(names[24]))
    }

    @Test func writesHeaderAndFooterAndAvoidsCollisions() throws {
        let home = try TempHome()
        let date = Date(timeIntervalSince1970: 1_796_558_400)
        let header = LogWriter.Header(
            command: ["/w/wine", "C:\\a b.exe"], runtimeID: "staging-11.23", renderer: .wined3d,
            workingDirectory: "/x", environment: [("WINEPREFIX", "/p")], start: date
        )
        let a = try LogWriter.create(in: home.url, exeName: "a b", header: header)
        let b = try LogWriter.create(in: home.url, exeName: "a b", header: header)
        #expect(a != b)
        #expect(LogWriter.isManagedLogName(a.lastPathComponent) && LogWriter.isManagedLogName(b.lastPathComponent))
        LogWriter.appendFooter(to: a, end: date, exitCode: 3)
        let text = try String(contentsOf: a, encoding: .utf8)
        #expect(text.contains("명령: /w/wine 'C:\\a b.exe'"))
        #expect(text.contains("런타임: staging-11.23"))
        #expect(text.contains("  WINEPREFIX=/p"))
        #expect(text.hasSuffix("종료 코드: 3\n"))
    }
}

@Suite("설정 파일 왕복")
struct ModelCodingTests {
    @Test func bottleJSONRoundTripWithExplicitNulls() throws {
        let home = try TempHome()
        let config = BottleConfig(name: "jp", locale: "ja_JP.UTF-8", env: ["A": "1"], dllOverrides: ["d3d9": "n,b"], createdAt: Date(timeIntervalSince1970: 1_796_558_400))
        try BottleStore(paths: home.paths).save(config)
        let text = try String(contentsOf: home.paths.bottleConfigFile("jp"), encoding: .utf8)
        #expect(text.contains("\"runtime\" : null"))
        #expect(!text.contains("rendererDlls"))
        #expect(try BottleStore(paths: home.paths).load("jp") == config)

        var dxvk = config
        dxvk.renderer = .dxvk
        dxvk.rendererDlls = ["d3d11", "dxgi"]
        dxvk.dxvkVersion = "1.10.3-20230507-repack"
        try BottleStore(paths: home.paths).save(dxvk)
        #expect(try BottleStore(paths: home.paths).load("jp") == dxvk)
    }

    @Test func bottleJSONFromSpecExampleDecodes() throws {
        let json = """
        {"name":"jp","runtime":null,"renderer":"wined3d","locale":"ja_JP.UTF-8","env":{},"dllOverrides":{},"createdAt":"2026-12-06T12:00:00Z"}
        """
        let config = try JSONFile.makeDecoder().decode(BottleConfig.self, from: Data(json.utf8))
        #expect(config.locale == "ja_JP.UTF-8")
        #expect(config.runtime == nil)
        #expect(config.rendererDlls == nil)
    }

    @Test func gamesJSONRoundTrip() throws {
        let home = try TempHome()
        let store = GameStore(paths: home.paths)
        let game = GameProfile(id: "sample-rpg", title: "예시 RPG", bottle: "jp", exe: "/Users/me/Games/sample-rpg/Game.exe")
        try store.add(game)
        #expect(throws: TequilaError.self) { try store.add(game) }
        let text = try String(contentsOf: home.paths.gamesFile, encoding: .utf8)
        #expect(text.contains("\"lastPlayedAt\" : null"))
        #expect(try store.all() == [game])
        var played = game
        played.lastPlayedAt = Date(timeIntervalSince1970: 1_796_558_400)
        try store.update(played)
        #expect(try store.get("sample-rpg") == played)
        try store.remove(["sample-rpg"])
        #expect(try store.all().isEmpty)
    }

    @Test func settingsRoundTrip() throws {
        let home = try TempHome()
        try Settings(defaultRuntime: "staging-11.23").save(home.paths)
        #expect(try Settings.load(home.paths).defaultRuntime == "staging-11.23")
    }
}

@Suite("WineLauncher (가짜 ProcessRunner)")
struct WineLauncherTests {
    /// 런타임 하나와 보틀 하나가 있는 임시 TEQUILA_HOME
    static func makeHome(config: BottleConfig = BottleConfig(name: "jp", locale: "ja_JP.UTF-8")) throws -> TempHome {
        let home = try TempHome()
        try JSONFile.write(RuntimeStoreTests.sampleInfo(), to: home.paths.runtimeInfoFile("staging-11.23"))
        try RuntimeStore(paths: home.paths).setDefault("staging-11.23")
        try BottleStore(paths: home.paths).save(config)
        try FileManager.default.createDirectory(
            at: home.paths.prefixDir(config.name).appendingPathComponent("drive_c/windows"), withIntermediateDirectories: true
        )
        return home
    }

    @Test func buildsArgumentsWorkingDirectoryAndLog() throws {
        let home = try Self.makeHome()
        let gameDir = home.url.appendingPathComponent("Games/My RPG", isDirectory: true)
        try FileManager.default.createDirectory(at: gameDir, withIntermediateDirectories: true)
        try Data().write(to: gameDir.appendingPathComponent("Game.exe"))

        let fake = FakeProcessRunner()
        let launcher = WineLauncher(paths: home.paths, runner: fake)
        let prepared = try launcher.prepare(LaunchOptions(
            bottle: "jp", command: .executable("Games/My RPG/Game.exe"), arguments: ["-a", "b c"],
            cliEnv: ["X": "1"], currentDirectory: home.url.path, inherited: ["PATH": "/usr/bin", "WINEPREFIX": "/bad"]
        ))
        let handle = try launcher.start(prepared)
        launcher.finish(prepared, exitCode: handle.wait())

        let req = try #require(fake.requests.last)
        #expect(req.executable == home.paths.runtimeDir("staging-11.23").appendingPathComponent("Wine Staging.app/Contents/Resources/wine/bin/wine").path)
        #expect(req.arguments == [gameDir.appendingPathComponent("Game.exe").path, "-a", "b c"])
        #expect(req.currentDirectory == gameDir.path)
        #expect(req.environment?["WINEPREFIX"] == home.paths.prefixDir("jp").path)
        #expect(req.environment?["LC_ALL"] == "ja_JP.UTF-8")
        #expect(req.environment?["X"] == "1")
        #expect(req.detached == false)
        let log = try #require(prepared.logFile)
        #expect(req.output == .file(log))
        #expect(log.deletingLastPathComponent() == home.paths.logsDir("jp"))
        #expect(log.lastPathComponent.hasSuffix("-Game.log"))
        let text = try String(contentsOf: log, encoding: .utf8)
        #expect(text.contains("LANG=ja_JP.UTF-8"))
        #expect(!text.contains("PATH="))
        #expect(text.hasSuffix("종료 코드: 0\n"))
    }

    @Test func windowsPathUsesWinepathForWorkingDirectory() throws {
        let home = try Self.makeHome()
        let fake = FakeProcessRunner()
        let windowsDir = home.paths.prefixDir("jp").appendingPathComponent("drive_c/windows").path
        fake.responder = { req in
            req.arguments.first == "winepath" ? ProcessResult(exitCode: 0, stdout: windowsDir + "\n") : nil
        }
        let prepared = try WineLauncher(paths: home.paths, runner: fake).prepare(LaunchOptions(
            bottle: "jp", command: .executable("C:\\windows\\notepad.exe"), detach: true, inherited: [:]
        ))
        #expect(fake.requests.first?.arguments == ["winepath", "-u", "C:\\windows"])
        #expect(prepared.request.arguments == ["C:\\windows\\notepad.exe"])
        #expect(prepared.request.currentDirectory == windowsDir)
        #expect(prepared.request.detached)
    }

    @Test func winepathFailureFallsBackToDosdevices() throws {
        let home = try Self.makeHome()
        let fake = FakeProcessRunner()
        fake.responder = { _ in ProcessResult(exitCode: 1) }
        let launcher = WineLauncher(paths: home.paths, runner: fake)
        let resolved = try BottleManager(paths: home.paths, runner: fake).resolve(BottleStore(paths: home.paths).load("jp"), inherited: [:])
        #expect(launcher.unixPath(forWindows: "C:\\windows", resolved: resolved) == home.paths.prefixDir("jp").path + "/dosdevices/c:/windows")
    }

    @Test func msiAndToolsBuildExpectedCommands() throws {
        let home = try Self.makeHome()
        let msi = home.url.appendingPathComponent("setup.msi")
        try Data().write(to: msi)
        let fake = FakeProcessRunner()
        let launcher = WineLauncher(paths: home.paths, runner: fake)
        let p1 = try launcher.prepare(LaunchOptions(bottle: "jp", command: .executable(msi.path), verbose: true, inherited: [:]))
        #expect(p1.request.arguments == ["msiexec", "/i", msi.path])
        #expect(p1.request.output == .tee(p1.logFile!))

        let p2 = try launcher.prepare(LaunchOptions(bottle: "jp", command: .tool(.winecfg), inherited: [:]))
        #expect(p2.request.arguments == ["winecfg"])
        #expect(p2.request.currentDirectory == home.paths.prefixDir("jp").appendingPathComponent("drive_c").path)

        let p3 = try launcher.prepare(LaunchOptions(bottle: "jp", command: .tool(.cmd), inherited: [:]))
        #expect(p3.request.output == .inherit)
        #expect(p3.logFile == nil)
    }

    @Test func dxvkRendererAddsOverridesToLaunch() throws {
        let home = try Self.makeHome(config: BottleConfig(name: "dx", renderer: .dxvk, dllOverrides: ["xinput1_3": "n"], rendererDlls: ["d3d11", "dxgi"]))
        let prepared = try WineLauncher(paths: home.paths, runner: FakeProcessRunner()).prepare(LaunchOptions(
            bottle: "dx", command: .tool(.explorer), game: GameProfile(id: "g", bottle: "dx", exe: "x", dllOverrides: ["dxgi": "b"]), inherited: [:]
        ))
        #expect(prepared.request.environment?["WINEDLLOVERRIDES"] == "d3d11=n,b;dxgi=b;xinput1_3=n")
    }

    @Test func missingPrefixIsEnvironmentError() throws {
        let home = try Self.makeHome()
        try FileManager.default.removeItem(at: home.paths.prefixDir("jp"))
        #expect(throws: TequilaError.environment("보틀 jp에 prefix가 없습니다 — `tequila reset jp`으로 다시 만드세요")) {
            try WineLauncher(paths: home.paths, runner: FakeProcessRunner()).prepare(LaunchOptions(bottle: "jp", command: .tool(.winecfg)))
        }
    }

    @Test func createRejectsBadNamesAndMissingRuntime() throws {
        let home = try TempHome()
        let manager = BottleManager(paths: home.paths, runner: FakeProcessRunner())
        #expect(throws: TequilaError.self) { try manager.create(name: "../x", runtime: nil, locale: nil) }
        do {
            try manager.create(name: "jp", runtime: nil, locale: nil)
            Issue.record("런타임 없음 오류가 나야 함")
        } catch let e as TequilaError {
            #expect(e.exitCode == 2)
        }
        #expect(!FileOps.exists(home.paths.bottleDir("jp")))
    }

    @Test func createRunsWinebootThenWineserverWait() throws {
        let home = try Self.makeHome()
        let fake = FakeProcessRunner()
        // wineboot가 prefix를 만든 것처럼 흉내 낸다
        let paths = home.paths
        fake.responder = { req in
            if req.arguments == ["wineboot", "--init"] {
                try? FileManager.default.createDirectory(at: paths.prefixDir("new").appendingPathComponent("drive_c/windows/system32"), withIntermediateDirectories: true)
            }
            return nil
        }
        try BottleManager(paths: home.paths, runner: fake).create(name: "new", runtime: nil, locale: "ja_JP.UTF-8")
        #expect(fake.requests.map(\.arguments) == [["wineboot", "--init"], ["-w"]])
        #expect(fake.requests[0].environment?["LANG"] == "ja_JP.UTF-8")
        #expect(fake.requests[1].executable.hasSuffix("/wineserver"))
        #expect(try BottleStore(paths: home.paths).load("new").locale == "ja_JP.UTF-8")
    }

    @Test func operationsCreateAddsJapaneseFonts() throws {
        let home = try Self.makeHome()
        let fake = FakeProcessRunner()
        let paths = home.paths
        fake.responder = { req in
            if req.arguments == ["wineboot", "--init"] {
                try? FileManager.default.createDirectory(at: paths.prefixDir("jp2").appendingPathComponent("drive_c/windows/system32"), withIntermediateDirectories: true)
            }
            return nil
        }
        let lines = LockedLines()
        let config = try BottleOperations(paths: home.paths, runner: fake).create(
            name: "jp2", runtime: nil, locale: "ja_JP.UTF-8", renderer: .wined3d, japaneseFonts: true, log: { lines.append($0) }
        )
        #expect(config.renderer == .wined3d)
        #expect(fake.requests.map { $0.arguments.first ?? "" } == ["wineboot", "-w", "regedit", "-w"])
        #expect(lines.all.contains("보틀 생성 완료: jp2"))
    }
}

final class LockedLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func append(_ s: String) { lock.lock(); lines.append(s); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return lines }
}
