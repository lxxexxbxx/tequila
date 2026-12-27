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
        inherited: [String: String] = ProcessInfo.processInfo.environment,
        appLocalDllOverrides: [String: String] = [:],
        recipe: RecipeLayer? = nil
    ) throws -> ResolvedBottle {
        let runtime = try runtimes.resolve(config.runtime)
        guard config.renderer.isSupported(by: runtime.flavor) else {
            throw TequilaError.user("보틀 \(config.name)의 렌더러 \(config.renderer.rawValue)는 런타임 \(runtime.id)에서 쓸 수 없습니다 — D3DMetal은 gptk 런타임에서만 됩니다 (`tequila renderer \(config.name) wined3d`로 바꾸세요)")
        }
        if config.renderer == .dxvk, let version = config.kosmicKrispVersion, !FileOps.exists(paths.kosmicKrispICD(version)) {
            throw TequilaError.user("보틀 \(config.name)의 DXVK가 쓰는 KosmicKrisp \(version)이 없습니다 — `tequila renderer \(config.name) dxvk --dxvk-version \(config.dxvkVersion ?? "")`로 다시 받으세요")
        }
        let prefix = paths.prefixDir(config.name)
        let layers = EnvironmentLayers(
            inherited: inherited,
            prefix: prefix.path,
            locale: config.locale,
            rendererDllOverrides: RendererOverrides.overrides(for: config),
            rendererEnv: RendererOverrides.environment(for: config, paths: paths),
            appLocalDllOverrides: appLocalDllOverrides,
            bottleEnv: config.env,
            bottleDllOverrides: config.dllOverrides,
            recipeEnv: recipe?.env ?? [:],
            recipeDllOverrides: recipe?.dllOverrides ?? [:],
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
        attachSaves attach: Bool = true,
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
        if attach { try attachSaves(name) }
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

    // MARK: - 세이브

    /// prefix를 게임 폴더의 세이브 폴더(~/games/saves/<보틀>)에 연결하고, 저장해 둔 레지스트리 세이브를 가져온다.
    /// 여러 번 실행해도 안전하다.
    @discardableResult
    public func attachSaves(_ name: String) throws -> (links: SaveManager.LinkResult, registry: [String]) {
        let config = try store.load(name)
        let saves = SaveManager(paths: paths)
        let links = try saves.ensureLinks(bottle: name)
        let registry = try saves.importRegistry(bottle: name) {
            guard try self.waitForServer(config, timeout: 30) else {
                throw TequilaError.environment("보틀 \(name)에서 Wine이 실행 중이라 레지스트리 세이브를 가져오지 못했습니다. 게임을 끄고 `tequila saves \(name)`을 실행하세요")
            }
        }
        return (links, registry)
    }

    /// wineserver가 끝날 때까지 기다린다 (끝날 때 레지스트리를 user.reg에 쓴다).
    /// timeout 안에 끝나지 않으면 false (기다리던 `wineserver -w`만 끝내고 wineserver는 그대로 둔다).
    @discardableResult
    public func waitForServer(_ config: BottleConfig, timeout: TimeInterval? = nil) throws -> Bool {
        let resolved = try resolve(config)
        let handle = try runner.start(ProcessRequest(
            executable: resolved.wineserver.path, arguments: ["-w"],
            environment: resolved.environment.variables, output: .discard
        ))
        guard let timeout else {
            _ = handle.wait()
            return true
        }
        let done = DispatchSemaphore(value: 0)
        // 전용 스레드: 공용 큐는 부르는 쪽(Task) 스레드가 모두 기다리는 중이면 새 스레드를 주지 않아 서로 멈춘다
        Thread.detachNewThread {
            _ = handle.wait()
            done.signal()
        }
        if done.wait(timeout: .now() + timeout) == .success { return true }
        handle.sendSignal(SIGTERM)
        return false
    }

    // MARK: - 초기화/삭제

    /// prefix/만 휴지통으로 보내고 다시 만든다. 설정은 유지한다.
    /// 세이브 폴더는 그대로 두고, 다시 만든 prefix에 연결한다.
    public func reset(_ name: String, progress: @Sendable (String) -> Void = { _ in }) throws {
        let config = try store.load(name)
        _ = try? killServer(config)
        _ = try? waitForServer(config, timeout: 10)
        _ = try? SaveManager(paths: paths).exportRegistry(bottle: name) // 버리는 prefix의 레지스트리 세이브를 먼저 챙긴다
        let prefix = paths.prefixDir(name)
        if FileOps.exists(prefix) {
            try FileOps.trash(prefix)
            progress("prefix를 휴지통으로 옮겼습니다")
        }
        progress("prefix 초기화 중 (wineboot --init)…")
        try initializePrefix(config)
        try attachSaves(name)
    }

    /// 보틀 디렉터리 전체를 휴지통으로 보낸다.
    @discardableResult
    public func delete(_ name: String) throws -> URL? {
        let config = try store.load(name)
        _ = try? killServer(config)
        _ = try? waitForServer(config, timeout: 10)
        _ = try? SaveManager(paths: paths).exportRegistry(bottle: name) // 세이브 폴더는 지우지 않는다
        let trashed = try FileOps.trash(paths.bottleDir(name))
        // 같은 이름으로 다시 만든 보틀은 새 보틀이다
        try? RecipeStateStore(paths: paths).update { $0.dismissed.removeAll { $0.bottle == name } }
        return trashed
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
