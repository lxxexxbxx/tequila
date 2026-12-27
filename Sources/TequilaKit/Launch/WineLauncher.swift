import Foundation

/// Wine 내장 도구
public enum WineTool: String, CaseIterable, Sendable {
    case winecfg, regedit, taskmgr, explorer, cmd
}

public enum LaunchCommand: Sendable, Equatable {
    /// macOS 경로 또는 C:\ 경로
    case executable(String)
    case tool(WineTool)
}

public struct LaunchOptions: Sendable {
    public var bottle: String
    public var command: LaunchCommand
    public var arguments: [String]
    public var cliEnv: [String: String]
    public var debug: Bool
    public var detach: Bool
    public var verbose: Bool
    public var game: GameProfile?
    public var recipe: RecipeLayer?
    public var currentDirectory: String
    public var inherited: [String: String]

    public init(
        bottle: String,
        command: LaunchCommand,
        arguments: [String] = [],
        cliEnv: [String: String] = [:],
        debug: Bool = false,
        detach: Bool = false,
        verbose: Bool = false,
        game: GameProfile? = nil,
        recipe: RecipeLayer? = nil,
        currentDirectory: String = FileManager.default.currentDirectoryPath,
        inherited: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.bottle = bottle
        self.command = command
        self.arguments = arguments
        self.cliEnv = cliEnv
        self.debug = debug
        self.detach = detach
        self.verbose = verbose
        self.game = game
        self.recipe = recipe
        self.currentDirectory = currentDirectory
        self.inherited = inherited
    }
}

public struct PreparedLaunch: Sendable {
    public var request: ProcessRequest
    /// 로그 파일. 터미널을 그대로 쓰는 cmd에는 없다.
    public var logFile: URL?
    public var warnings: [String]
    public var resolved: ResolvedBottle
    public var target: ExecutableTarget?
    /// 사람에게 알릴 참고 (경고는 아님)
    public var notes: [String] = []
}

/// exe 실행 명령을 조합하고 로그를 남긴다.
public final class WineLauncher: Sendable {
    public let paths: Paths
    let runner: any ProcessRunner
    let bottles: BottleManager

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
        self.bottles = BottleManager(paths: paths, runner: runner)
    }

    public func prepare(_ options: LaunchOptions) throws -> PreparedLaunch {
        let config = try bottles.store.load(options.bottle)
        let prefix = paths.prefixDir(config.name)
        guard FileOps.isDirectory(prefix) else {
            throw TequilaError.environment("보틀 \(config.name)에 prefix가 없습니다 — `tequila reset \(config.name)`으로 다시 만드세요")
        }
        // 세이브 폴더 연결을 확인한다 (Wine이 prefix를 갱신하면서 Documents 링크를 되돌릴 수 있다)
        var saveWarnings: [String] = []
        do {
            let links = try SaveManager(paths: paths).ensureLinks(bottle: config.name)
            if !links.conflicts.isEmpty {
                saveWarnings.append("세이브 폴더에 이미 있어 prefix 쪽을 휴지통으로 보냈습니다: \(links.conflicts.joined(separator: ", "))")
            }
        } catch {
            saveWarnings.append("세이브 폴더 연결 실패: \(error.localizedDescription)")
        }
        var target: ExecutableTarget?
        if case .executable(let input) = options.command {
            target = try ExecutableTarget.classify(input, currentDirectory: options.currentDirectory, homeDirectory: paths.userHome.path)
        }
        // 실행 파일 폴더의 MSVC 런타임을 쓰게 한다 (Wine은 내장 런타임을 먼저 쓴다)
        let appLocal = target.flatMap { AppLocalRuntime.directory(of: $0, prefix: prefix) }
            .map(AppLocalRuntime.overrides(inDirectory:)) ?? [:]
        let resolved = try bottles.resolve(
            config, game: options.game, cliEnv: options.cliEnv, debug: options.debug, inherited: options.inherited,
            appLocalDllOverrides: appLocal, recipe: options.recipe
        )
        let env = resolved.environment.variables

        let wineArgs: [String]
        var workingDirectory: String
        var output: ProcessOutput
        let logName: String

        switch options.command {
        case .executable:
            let t = target!
            wineArgs = t.wineArguments(extra: options.arguments)
            if let dir = t.macDirectory {
                workingDirectory = dir
            } else {
                workingDirectory = unixPath(forWindows: t.windowsDirectory ?? "C:\\", resolved: resolved)
            }
            logName = t.baseName
            output = .file(URL(fileURLWithPath: "/dev/null")) // 아래에서 로그 파일로 바꾼다
        case .tool(let tool):
            wineArgs = [tool.rawValue] + options.arguments
            workingDirectory = prefix.appendingPathComponent("drive_c").path
            logName = tool.rawValue
            output = tool == .cmd ? .inherit : .file(URL(fileURLWithPath: "/dev/null"))
        }
        if !FileOps.isDirectory(URL(fileURLWithPath: workingDirectory)) {
            workingDirectory = prefix.appendingPathComponent("drive_c").path
        }

        var logFile: URL?
        if output != .inherit {
            let log = try LogWriter.create(
                in: paths.logsDir(config.name),
                exeName: logName,
                header: LogWriter.Header(
                    command: [resolved.wine.path] + wineArgs,
                    runtimeID: resolved.runtime.id,
                    renderer: config.renderer,
                    workingDirectory: workingDirectory,
                    environment: resolved.environment.loggedVariables,
                    start: Date(),
                    recipe: options.recipe
                )
            )
            LogWriter.prune(paths.logsDir(config.name))
            logFile = log
            output = (options.verbose && !options.detach) ? .tee(log) : .file(log)
        }

        let request = ProcessRequest(
            executable: resolved.wine.path,
            arguments: wineArgs,
            environment: env,
            currentDirectory: workingDirectory,
            output: output,
            detached: options.detach
        )
        var notes: [String] = []
        if !appLocal.isEmpty {
            notes.append("실행 파일 폴더의 MSVC 런타임을 씁니다: \(appLocal.keys.sorted().joined(separator: ", "))")
        }
        return PreparedLaunch(
            request: request, logFile: logFile, warnings: resolved.environment.warnings + saveWarnings, resolved: resolved, target: target,
            notes: notes
        )
    }

    public func start(_ prepared: PreparedLaunch) throws -> any ProcessHandle {
        try runner.start(prepared.request)
    }

    /// 로그 끝에 종료 시각과 종료 코드를 적는다.
    public func finish(_ prepared: PreparedLaunch, exitCode: Int32) {
        if let log = prepared.logFile {
            LogWriter.appendFooter(to: log, end: Date(), exitCode: exitCode)
        }
    }

    /// 보틀의 wineserver를 끝낸다 (Ctrl+C 후 5초 안에 끝나지 않을 때).
    public func killServer(_ prepared: PreparedLaunch) {
        _ = try? runner.run(ProcessRequest(
            executable: prepared.resolved.wineserver.path, arguments: ["-k"],
            environment: prepared.resolved.environment.variables
        ))
    }

    /// `wine winepath -u`로 Windows 경로를 macOS 경로로 바꾼다. 실패하면 dosdevices 경로로 계산한다.
    func unixPath(forWindows path: String, resolved: ResolvedBottle) -> String {
        if let result = try? runner.run(ProcessRequest(
            executable: resolved.wine.path, arguments: ["winepath", "-u", path],
            environment: resolved.environment.variables
        )), result.succeeded,
            let line = result.stdout.split(separator: "\n").last.map(String.init),
            line.hasPrefix("/") {
            return line
        }
        let drive = String(path.prefix(2)).lowercased()
        let rest = path.dropFirst(2).replacingOccurrences(of: "\\", with: "/")
        return resolved.prefix.appendingPathComponent("dosdevices/\(drive)").path + (rest.hasPrefix("/") ? rest : "/" + rest)
    }
}
