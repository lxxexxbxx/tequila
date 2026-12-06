import Foundation

/// 보틀에 적용할 최종 실행 정보.
public struct ResolvedBottle: Sendable {
    public var config: BottleConfig
    public var runtime: RuntimeInfo
    public var environment: ComposedEnvironment
    public var wine: URL
    public var wineserver: URL
    public var prefix: URL
}

/// 보틀 생성, 초기화, 삭제와 wineserver 제어.
public final class BottleManager: Sendable {
    public let paths: Paths
    public let store: BottleStore
    public let runtimes: RuntimeStore
    let runner: any ProcessRunner

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.store = BottleStore(paths: paths)
        self.runtimes = RuntimeStore(paths: paths)
        self.runner = runner
    }

    // MARK: - 환경

    /// 설정을 합쳐 최종 환경과 런타임을 정한다.
    public func resolve(
        _ config: BottleConfig,
        game: GameProfile? = nil,
        cliEnv: [String: String] = [:],
        debug: Bool = false,
        inherited: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> ResolvedBottle {
        let runtime = try runtimes.resolve(config.runtime)
        let prefix = paths.prefixDir(config.name)
        let layers = EnvironmentLayers(
            inherited: inherited,
            prefix: prefix.path,
            locale: config.locale,
            rendererDllOverrides: RendererOverrides.overrides(for: config),
            bottleEnv: config.env,
            bottleDllOverrides: config.dllOverrides,
            gameEnv: game?.env ?? [:],
            gameDllOverrides: game?.dllOverrides ?? [:],
            cliEnv: cliEnv,
            debug: debug
        )
        return ResolvedBottle(
            config: config,
            runtime: runtime,
            environment: EnvironmentBuilder.build(layers),
            wine: runtimes.wineURL(runtime),
            wineserver: runtimes.wineserverURL(runtime),
            prefix: prefix
        )
    }

    // MARK: - 생성/초기화

    /// 디렉터리와 bottle.json을 만들고 prefix를 초기화한다. 실패하면 보틀 디렉터리를 휴지통으로 보낸다.
    @discardableResult
    public func create(
        name: String,
        runtime: String?,
        locale: String?,
        renderer: Renderer = .wined3d,
        progress: @Sendable (String) -> Void = { _ in }
    ) throws -> BottleConfig {
        try Identifier.validate(name, kind: "보틀")
        let dir = paths.bottleDir(name)
        guard !FileOps.exists(dir) else {
            throw TequilaError.user("이미 있는 보틀입니다: \(name)")
        }
        // 런타임이 없으면 디렉터리를 만들기 전에 실패한다.
        let info = try runtimes.resolve(runtime)

        let config = BottleConfig(name: name, runtime: runtime, renderer: renderer, locale: locale)
        try FileManager.default.createDirectory(at: paths.logsDir(name), withIntermediateDirectories: true)
        do {
            try store.save(config)
            progress("prefix 초기화 중 (\(info.id), wineboot --init)…")
            try initializePrefix(config)
        } catch {
            _ = try? FileOps.trash(dir)
            throw error
        }
        return config
    }

    /// `wine wineboot --init` 후 `wineserver -w`로 끝날 때까지 기다린다.
    public func initializePrefix(_ config: BottleConfig) throws {
        let resolved = try resolve(config)
        try FileManager.default.createDirectory(at: paths.logsDir(config.name), withIntermediateDirectories: true)
        let args = ["wineboot", "--init"]
        let log = try LogWriter.create(
            in: paths.logsDir(config.name),
            exeName: "wineboot",
            header: LogWriter.Header(
                command: [resolved.wine.path] + args,
                runtimeID: resolved.runtime.id,
                renderer: config.renderer,
                workingDirectory: nil,
                environment: resolved.environment.loggedVariables,
                start: Date()
            )
        )
        LogWriter.prune(paths.logsDir(config.name))

        let boot = try runner.start(ProcessRequest(
            executable: resolved.wine.path, arguments: args,
            environment: resolved.environment.variables, output: .file(log)
        ))
        let code = boot.wait()
        let wait = try runner.run(ProcessRequest(
            executable: resolved.wineserver.path, arguments: ["-w"],
            environment: resolved.environment.variables
        ))
        LogWriter.appendFooter(to: log, end: Date(), exitCode: code)

        let systemDir = resolved.prefix.appendingPathComponent("drive_c/windows/system32")
        guard code == 0, FileOps.isDirectory(systemDir) else {
            let tail = Self.tail(of: log, lines: 15)
            throw TequilaError.environment("prefix 초기화 실패 (wineboot 종료 코드 \(code), wineserver -w 종료 코드 \(wait.exitCode))\n\(tail)")
        }
    }

    // MARK: - 초기화/삭제

    /// prefix/만 휴지통으로 보내고 다시 만든다. 설정은 유지한다.
    public func reset(_ name: String, progress: @Sendable (String) -> Void = { _ in }) throws {
        let config = try store.load(name)
        _ = try? killServer(config)
        let prefix = paths.prefixDir(name)
        if FileOps.exists(prefix) {
            try FileOps.trash(prefix)
            progress("prefix를 휴지통으로 옮겼습니다")
        }
        progress("prefix 초기화 중 (wineboot --init)…")
        try initializePrefix(config)
    }

    /// 보틀 디렉터리 전체를 휴지통으로 보낸다.
    @discardableResult
    public func delete(_ name: String) throws -> URL? {
        let config = try store.load(name)
        _ = try? killServer(config)
        return try FileOps.trash(paths.bottleDir(name))
    }

    // MARK: - wineserver

    /// 보틀의 wineserver에 -k를 보낸다.
    @discardableResult
    public func killServer(_ config: BottleConfig) throws -> ProcessResult {
        let resolved = try resolve(config)
        return try runner.run(ProcessRequest(
            executable: resolved.wineserver.path, arguments: ["-k"],
            environment: resolved.environment.variables
        ))
    }

    public func diskUsage(_ name: String) -> Int64 {
        FileOps.allocatedSize(of: paths.bottleDir(name))
    }

    static func tail(of url: URL, lines: Int) -> String {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        let all = text.split(separator: "\n", omittingEmptySubsequences: false)
        return all.suffix(lines).joined(separator: "\n") + "\n(전체 로그: \(url.path))"
    }
}
