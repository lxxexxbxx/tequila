import Foundation

/// 게임 프로필 하나를 실행한 상태. CLI(`tequila play`)와 GUI가 함께 씀
///
/// `start`가 실행 방식(Wine / 맥용 NW.js)에 맞게 시작하고 마지막 실행 시각을 갱신함
/// 끝나면 `finish(exitCode:)`로 로그를 마무리하고 (Wine이면) 레지스트리 세이브를 내보냄
public final class GameLaunch: Sendable {
    public let game: GameProfile
    public let handle: any ProcessHandle
    public let logFile: URL?
    public let warnings: [String]
    /// 사람에게 알릴 참고 (예: 앱 폴더의 MSVC 런타임을 씀)
    public var notes: [String] { wine?.prepared.notes ?? [] }
    /// 사람이 읽을 실행 방식 (예: "jp 보틀", "맥용 NW.js 0.121.0")
    public let runnerDescription: String

    let paths: Paths
    let runner: any ProcessRunner
    let wine: (launcher: WineLauncher, prepared: PreparedLaunch)?

    init(game: GameProfile, handle: any ProcessHandle, logFile: URL?, warnings: [String], runnerDescription: String,
         paths: Paths, runner: any ProcessRunner, wine: (launcher: WineLauncher, prepared: PreparedLaunch)?) {
        self.game = game
        self.handle = handle
        self.logFile = logFile
        self.warnings = warnings
        self.runnerDescription = runnerDescription
        self.paths = paths
        self.runner = runner
        self.wine = wine
    }

    public struct Options: Sendable {
        public var extraEnv: [String: String]
        public var debug: Bool
        /// 시작한 쪽(터미널, 앱)이 끝나도 게임이 계속 돌게 새 세션으로 띄움
        public var detach: Bool
        /// 로그를 터미널에도 보여 줌 (CLI 전용)
        public var verbose: Bool
        /// 게임의 레시피 값을 합침. false면 이번 실행만 빼고 켬
        public var useRecipe: Bool

        public init(extraEnv: [String: String] = [:], debug: Bool = false, detach: Bool = false, verbose: Bool = false, useRecipe: Bool = true) {
            self.extraEnv = extraEnv
            self.debug = debug
            self.detach = detach
            self.verbose = verbose
            self.useRecipe = useRecipe
        }
    }

    /// 게임을 시작하고 games.json의 마지막 실행 시각을 갱신함
    public static func start(_ game: GameProfile, paths: Paths, runner: any ProcessRunner, options: Options = .init()) throws -> GameLaunch {
        let launch: GameLaunch
        switch game.launcher {
        case .wine: launch = try startWine(game, paths: paths, runner: runner, options: options)
        case .nwjs: launch = try startNWJS(game, paths: paths, runner: runner, options: options)
        }
        try? GameStore(paths: paths).markPlayed(game.id)
        return launch
    }

    static func startWine(_ game: GameProfile, paths: Paths, runner: any ProcessRunner, options: Options) throws -> GameLaunch {
        let launcher = WineLauncher(paths: paths, runner: runner)
        var warnings: [String] = []
        var recipe: RecipeLayer?
        if options.useRecipe {
            // 상태 파일이 깨졌다고 레시피와 상관없는 게임까지 막지 않음
            if (try? RecipeStateStore(paths: paths).load()) == nil {
                warnings.append(L("\(paths.recipeStateFile.lastPathComponent)을 읽지 못해 레시피 없이 켭니다: \(paths.recipeStateFile.path)"))
            } else {
                recipe = try RecipeLayer.active(for: game, paths: paths)
            }
        }
        // Windows 화면에 보이는 Steam은 Dock 아이콘 없이 (SteamNoDock). 직접 넣은 값이 있으면 그대로 둠
        let extraEnv = SteamNoDock.environment(for: game, paths: paths).merging(options.extraEnv) { _, mine in mine }
        let prepared = try launcher.prepare(LaunchOptions(
            bottle: game.bottle, command: .executable(game.exe), arguments: SteamViewer.launchArguments(for: game),
            cliEnv: extraEnv, debug: options.debug, detach: options.detach, verbose: options.verbose, game: game, recipe: recipe
        ))
        let handle = try launcher.start(prepared)
        return GameLaunch(
            game: game, handle: handle, logFile: prepared.logFile, warnings: warnings + prepared.warnings,
            runnerDescription: L("\(game.bottle) 보틀"), paths: paths, runner: runner, wine: (launcher, prepared)
        )
    }

    static func startNWJS(_ game: GameProfile, paths: Paths, runner: any ProcessRunner, options: Options) throws -> GameLaunch {
        let manager = NWJSManager(paths: paths, runner: runner)
        guard let nwjs = manager.executable() else {
            throw TequilaError.user(L("맥용 NW.js가 없습니다. 먼저 설치하세요: tequila nwjs install"))
        }
        let exe = HomePath.expand(game.exe, home: paths.userHome.path)
        guard let appDir = NWJSApp.appDirectory(forExe: exe) else {
            throw TequilaError.user(L("NW.js 게임 폴더가 아닙니다 (exe 옆에 nw.dll, package.json 필요): \(game.exe), Wine으로 실행하려면 tequila game launcher \(game.id) wine"))
        }
        let work = paths.nwjsGameDir(game.id)
        let runDir = try NWJSApp.runDirectory(appDir: appDir, id: game.id, workDir: work)
        let arguments = ["--user-data-dir=\(work.appendingPathComponent("profile").path)"] + game.args + [runDir.path]
        let version = manager.installedVersions().first ?? "?"

        let logsDir = paths.logsDir(game.bottle)
        let log = try LogWriter.createNative(
            in: logsDir, exeName: game.id, command: [nwjs.path] + arguments,
            runner: L("맥용 NW.js \(version)"), workingDirectory: appDir.path, start: Date()
        )
        _ = LogWriter.prune(logsDir)
        var env = ProcessInfo.processInfo.environment
        for (k, v) in game.env.merging(options.extraEnv, uniquingKeysWith: { $1 }) { env[k] = v }
        let handle = try runner.start(ProcessRequest(
            executable: nwjs.path, arguments: arguments, environment: env, currentDirectory: appDir.path,
            output: (options.verbose && !options.detach) ? .tee(log) : .file(log), detached: options.detach
        ))
        return GameLaunch(
            game: game, handle: handle, logFile: log, warnings: [], runnerDescription: L("맥용 NW.js \(version)"),
            paths: paths, runner: runner, wine: nil
        )
    }

    /// 게임이 끝난 뒤: 로그에 종료 코드를 적고, Wine이면 레지스트리 세이브를 세이브 폴더로 내보냄
    /// 사람에게 알릴 문장들을 돌려줌
    @discardableResult
    public func finish(exitCode: Int32) -> [String] {
        guard let wine else {
            if let logFile { LogWriter.appendFooter(to: logFile, end: Date(), exitCode: exitCode) }
            return []
        }
        wine.launcher.finish(wine.prepared, exitCode: exitCode)
        // wineserver가 끝나면서 user.reg를 쓰므로 잠깐(최대 10초) 기다림
        let bottles = BottleManager(paths: paths, runner: runner)
        if let config = try? bottles.store.load(game.bottle) {
            _ = try? bottles.waitForServer(config, timeout: 10)
        }
        do {
            let saves = SaveManager(paths: paths)
            let result = try saves.exportRegistry(bottle: game.bottle)
            guard result.changed > 0 else { return [] }
            let file = HomePath.abbreviate(saves.registryFile(game.bottle).path, home: paths.userHome.path)
            return [L("레지스트리 세이브 저장: \(file) (키 \(result.changed)개 갱신)")]
        } catch {
            return [L("레지스트리 세이브 저장 실패: \(error.localizedDescription)")]
        }
    }

    /// 정상 종료 요청 (SIGINT)
    public func interrupt() { handle.sendSignal(SIGINT) }

    /// 강제 종료: Wine이면 보틀의 wineserver -k, NW.js면 SIGKILL
    public func forceStop() {
        if let wine {
            wine.launcher.killServer(wine.prepared)
        } else {
            handle.sendSignal(SIGKILL)
        }
    }
}
