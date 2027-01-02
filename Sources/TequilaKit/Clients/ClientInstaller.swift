import Foundation

/// 클라이언트를 설치하는 데 필요한 것. `ClientApp.known`에 함께 적음
public struct ClientSetup: Sendable, Hashable {
    /// 늘 최신 설치 파일을 주는 주소
    public var url: URL
    public var fileName: String
    /// 실제로 설치해 본 파일. 주소의 파일이 새 버전으로 바뀌면 다를 수 있어, 다르면 돌리기 전에 물음
    public var size: Int64
    public var sha256: String
    /// 설치할 보틀과 그 설정
    public var bottle: String
    public var locale: String?
    public var dllOverrides: [String: String]
    /// 설치가 끝났는지 볼 프로세스 (설치 파일이 먼저 끝나고 도우미가 남을 수 있음)
    public var processNames: [String]
}

/// 새 맥에서 클라이언트(STOVE)를 쓸 수 있게 만듦: 보틀 → DLL 설정 → 설치 파일 → WebView2.
/// 끝난 단계는 건너뛰므로 실패한 뒤 다시 부르면 이어 감. 설치 프로그램이 띄우는 창은 사용자가 누름
public struct ClientInstaller: Sendable {
    public struct Download: Equatable, Sendable {
        public var name: String
        /// 모르면 nil (WebView2는 설치 프로그램이 스스로 받음)
        public var size: Int64?
        public var downloaded: Bool

        /// "DXVK 3.2 (받기 28.4MB)"
        public var summary: String {
            downloaded ? L("\(name) (받아 둔 파일 사용)") : L("\(name) (받기 \(size.map(FileOps.formatBytes) ?? L("수백 MB")))")
        }
    }

    public typealias Fetch = @Sendable (_ url: URL, _ target: URL, _ progress: @escaping @Sendable (Int64, Int64) -> Void) throws -> Void

    let client: ClientApp
    let setup: ClientSetup
    let paths: Paths
    let runner: any ProcessRunner
    let macOSMajor: Int
    let fetch: Fetch
    /// 설치 프로그램이 끝난 뒤 실행 파일이 보이기를 기다리는 시간
    var settleTime: TimeInterval = 10

    public init(client: ClientApp, paths: Paths, runner: any ProcessRunner, macOSMajor: Int = MacInfo.macOSMajor,
                fetch: @escaping Fetch = { try Downloader.download(from: $0, to: $1, progress: $2) }) throws {
        guard let setup = client.setup else { throw TequilaError.user(L("여기서 설치할 수 없는 클라이언트입니다: \(client.name)")) }
        self.client = client
        self.setup = setup
        self.paths = paths
        self.runner = runner
        self.macOSMajor = macOSMajor
        self.fetch = fetch
    }

    public var bottle: String { setup.bottle }
    /// 확인한 구성이 KosmicKrisp를 씀
    public var minimumMacOS: Int? { macOSMajor < RendererManager.kosmicKrispMinimumMacOS ? RendererManager.kosmicKrispMinimumMacOS : nil }

    private var file: URL { paths.downloadsDir.appendingPathComponent(setup.fileName) }

    /// 클라이언트와 WebView2까지 다 있음. WebView2가 없으면 클라이언트가 말없이 꺼짐
    public var isFinished: Bool { client.isInstalled(in: bottle, paths: paths) && hasWebView2 }

    private var hasWebView2: Bool { WebView2Installer.installedVersion(prefix: paths.prefixDir(bottle)) != nil }

    /// 앞으로 받을 것
    public func downloads() -> [Download] {
        var list: [Download] = []
        if !client.isInstalled(in: bottle, paths: paths) {
            list.append(Download(name: L("\(client.name) 설치 파일"), size: setup.size, downloaded: FileOps.fileSize(file) == setup.size))
        }
        if !hasWebView2 {
            list.append(Download(name: "Microsoft WebView2", size: nil, downloaded: false))
        }
        let config = try? BottleStore(paths: paths).load(bottle)
        if needsDXVK(config) {
            let archive = "dxvk-v\(Pinned.dxvk).tar.gz"
            list.append(Download(name: "DXVK \(Pinned.dxvk)", size: RecipeNeeds.sizes[archive],
                                 downloaded: FileOps.exists(paths.dxvkDir(Pinned.dxvk)) || has(archive)))
            let driver = "kosmickrisp-\(Pinned.kosmicKrisp)-x86_64.zip"
            list.append(Download(name: "KosmicKrisp \(Pinned.kosmicKrisp)", size: RecipeNeeds.sizes[driver],
                                 downloaded: KosmicKrispManager.newestInstalled(paths: paths) != nil || has(driver)))
        }
        return list
    }

    private func has(_ archive: String) -> Bool {
        RecipeNeeds.sizes[archive].map { FileOps.fileSize(paths.downloadsDir.appendingPathComponent(archive)) == $0 } ?? false
    }

    private func needsDXVK(_ config: BottleConfig?) -> Bool {
        guard let config, config.renderer == .dxvk, let driver = config.kosmicKrispVersion else { return true }
        return !FileOps.exists(paths.kosmicKrispICD(driver))
    }

    /// acceptDifferentFile: 받은 파일이 확인한 것과 다를 때 계속할지 물음 (받은 파일의 설명을 넘김)
    public func install(
        acceptDifferentFile: (String) -> Bool,
        log: @escaping @Sendable (String) -> Void = { _ in },
        renderer: @escaping @Sendable (RendererEvent) -> Void = { _ in },
        progress: @escaping @Sendable (_ received: Int64, _ total: Int64) -> Void = { _, _ in }
    ) throws {
        if let minimum = minimumMacOS { throw TequilaError.user(L("\(client.name)에는 macOS \(minimum) 이상이 필요합니다")) }

        try step(L("\(bottle) 보틀 준비"), log) { try prepareBottle(log: log, renderer: renderer) }

        if client.isInstalled(in: bottle, paths: paths) {
            log(L("\(client.name)가 이미 설치돼 있습니다"))
        } else {
            try step(L("\(client.name) 설치 파일 받기"), log) { try download(acceptDifferentFile, log: log, progress: progress) }
            try step(L("\(client.name) 설치"), log) { try runSetup(log: log) }
        }

        let webView2 = WebView2Installer(paths: paths, runner: runner)
        if webView2.installedVersion(bottle: bottle) == nil {
            try step(L("WebView2 설치 (인터넷에서 수백 MB를 받습니다)"), log) { try webView2.install(bottle: bottle, progress: progress) }
        }
        log(L("\(client.name) 설치 완료"))
    }

    /// 어느 단계에서 실패했는지 오류에 남김
    private func step<T>(_ name: String, _ log: (String) -> Void, _ work: () throws -> T) throws {
        log(name)
        do {
            _ = try work()
        } catch {
            let kind = (error as? TequilaError)?.kind ?? .environment
            throw TequilaError(kind: kind, message: "\(name): \(error.localizedDescription)")
        }
    }

    private func prepareBottle(log: @escaping @Sendable (String) -> Void, renderer: @escaping @Sendable (RendererEvent) -> Void) throws {
        let store = BottleStore(paths: paths)
        if !store.exists(bottle) {
            try BottleOperations(paths: paths, runner: runner).create(name: bottle, runtime: nil, locale: setup.locale, renderer: .wined3d, log: log)
        }
        var config = try store.load(bottle)
        let before = config
        if config.locale?.isEmpty ?? true { config.locale = setup.locale }
        // 설치 도우미가 Wine 내장 런타임으로는 바로 죽음. 설치 파일을 돌리기 전에 넣어야 함
        let mine = DllOverrides.merge([config.dllOverrides])
        for (name, mode) in setup.dllOverrides where mine[name] == nil { config.dllOverrides[name] = mode }

        // 클라이언트가 켜져 있으면 WebView2 설치도 끝나지 않음
        if config != before || needsDXVK(config) || !isFinished {
            let activity = BottleActivity(paths: paths, runner: runner)
            let games = try activity.games(in: bottle)
            guard games.isEmpty else {
                throw TequilaError.user(L("게임이 돌고 있습니다 (\(games.joined(separator: ", "))). 게임을 끈 뒤 다시 눌러 주세요"))
            }
            try activity.stop(bottle)
        }
        if config != before { try store.save(config) }
        if needsDXVK(config) {
            try RendererManager(paths: paths, runner: runner).switchRenderer(bottle: bottle, to: .dxvk, dxvkVersion: Pinned.dxvk, events: renderer)
        }
    }

    private func download(_ acceptDifferentFile: (String) -> Bool, log: (String) -> Void, progress: @escaping @Sendable (Int64, Int64) -> Void) throws {
        if FileOps.fileSize(file) == setup.size, try FileOps.sha256(of: file) == setup.sha256 {
            log(L("받아 둔 설치 파일을 씁니다"))
            return
        }
        // 받다 말았거나 지난번에 거절한 파일임
        if FileOps.exists(file) { FileOps.removeTemporary(file) }
        try FileManager.default.createDirectory(at: paths.downloadsDir, withIntermediateDirectories: true)
        try fetch(setup.url, file, progress)
        let sha = try FileOps.sha256(of: file)
        guard sha != setup.sha256 else { return }
        let size = FileOps.formatBytes(FileOps.fileSize(file) ?? 0)
        guard acceptDifferentFile("\(setup.fileName), \(size), sha256 \(sha)") else {
            FileOps.removeTemporary(file)
            throw TequilaError.user(L("확인한 설치 파일과 다릅니다. \(client.name)가 새 버전을 냈을 수 있습니다. 설치하지 않았습니다"))
        }
    }

    private func runSetup(log: (String) -> Void) throws {
        let manager = BottleManager(paths: paths, runner: runner)
        let resolved = try manager.resolve(try manager.store.load(bottle))
        let result = try runner.run(ProcessRequest(
            executable: resolved.wine.path, arguments: [file.path], environment: resolved.environment.variables,
            currentDirectory: paths.downloadsDir.path
        ))
        // 사용자가 설치 창을 보고 있을 수 있어 도우미가 끝날 때까지 기다림
        while try helperIsRunning() { Thread.sleep(forTimeInterval: 2) }
        let deadline = Date().addingTimeInterval(settleTime)
        while !client.isInstalled(in: bottle, paths: paths), Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        guard client.isInstalled(in: bottle, paths: paths) else {
            throw TequilaError.environment(L("\(client.name)가 설치되지 않았습니다 (설치 프로그램 종료 코드 \(result.exitCode))"))
        }
        // 설치가 끝나며 스스로 켜진 클라이언트를 끔. 켜 둔 채로는 WebView2 설치가 끝나지 않음
        try BottleActivity(paths: paths, runner: runner).stop(bottle)
    }

    private func helperIsRunning() throws -> Bool {
        let result = try runner.run(ProcessRequest(executable: "/bin/ps", arguments: ["-axo", "command="]))
        return result.stdout.split(separator: "\n").contains { line in
            ExecutableTarget.isWindowsPath(String(line)) && setup.processNames.contains { line.localizedCaseInsensitiveContains("\\" + $0) }
        }
    }
}
