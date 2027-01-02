import Foundation

/// 새 기기에서 그대로 재현할 수 있는 설정 묶음 (~/games/tequila-setup.json).
///
/// 게임 폴더와 함께 다른 맥으로 옮긴 뒤 `tequila init`을 실행하면 런타임 설치, 보틀 생성,
/// 렌더러/폰트 적용, 게임 등록을 한 번에 함. prefix나 런타임 바이너리는 담지 않음
public struct SetupFile: Codable, Equatable, Sendable {
    public struct RuntimeRef: Codable, Equatable, Hashable, Sendable {
        public var flavor: WineFlavor
        public var version: String
        public var id: String { RuntimeInfo.makeID(flavor: flavor, version: version) }

        public init(flavor: WineFlavor, version: String) {
            self.flavor = flavor
            self.version = version
        }
    }

    public struct BottleSetup: Codable, Equatable, Sendable {
        public var name: String
        /// 런타임 id. nil이면 기본 런타임
        public var runtime: String?
        public var locale: String?
        public var renderer: Renderer
        public var dxvkVersion: String?
        public var env: [String: String]
        public var dllOverrides: [String: String]
        /// `tequila fonts <name> --jp` 적용 여부
        public var japaneseFonts: Bool
        /// `tequila mesa <name> on` (OpenGL을 Mesa zink로)
        public var mesa: Bool
        /// `tequila webview2 <name> install`
        public var webView2: Bool

        public init(name: String, runtime: String? = nil, locale: String? = nil, renderer: Renderer = .wined3d, dxvkVersion: String? = nil, env: [String: String] = [:], dllOverrides: [String: String] = [:], japaneseFonts: Bool = false, mesa: Bool = false, webView2: Bool = false) {
            self.name = name
            self.runtime = runtime
            self.locale = locale
            self.renderer = renderer
            self.dxvkVersion = dxvkVersion
            self.env = env
            self.dllOverrides = dllOverrides
            self.japaneseFonts = japaneseFonts
            self.mesa = mesa
            self.webView2 = webView2
        }

        enum CodingKeys: String, CodingKey { case name, runtime, locale, renderer, dxvkVersion, env, dllOverrides, japaneseFonts, mesa, webView2 }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            runtime = try c.decodeIfPresent(String.self, forKey: .runtime)
            locale = try c.decodeIfPresent(String.self, forKey: .locale)
            renderer = try c.decodeIfPresent(Renderer.self, forKey: .renderer) ?? .wined3d
            dxvkVersion = try c.decodeIfPresent(String.self, forKey: .dxvkVersion)
            env = try c.decodeIfPresent([String: String].self, forKey: .env) ?? [:]
            dllOverrides = try c.decodeIfPresent([String: String].self, forKey: .dllOverrides) ?? [:]
            japaneseFonts = try c.decodeIfPresent(Bool.self, forKey: .japaneseFonts) ?? false
            mesa = try c.decodeIfPresent(Bool.self, forKey: .mesa) ?? false
            webView2 = try c.decodeIfPresent(Bool.self, forKey: .webView2) ?? false
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(name, forKey: .name)
            try c.encode(runtime, forKey: .runtime)
            try c.encode(locale, forKey: .locale)
            try c.encode(renderer, forKey: .renderer)
            try c.encode(dxvkVersion, forKey: .dxvkVersion)
            try c.encode(env, forKey: .env)
            try c.encode(dllOverrides, forKey: .dllOverrides)
            try c.encode(japaneseFonts, forKey: .japaneseFonts)
            // 예전 설정 파일과 같은 모양을 유지하려고 켠 것만 씀
            if mesa { try c.encode(mesa, forKey: .mesa) }
            if webView2 { try c.encode(webView2, forKey: .webView2) }
        }
    }

    public struct GameSetup: Codable, Equatable, Sendable {
        public var id: String
        public var title: String?
        public var bottle: String
        /// ~/games/... 처럼 홈 기준 경로 또는 C:\ 경로
        public var exe: String
        public var args: [String]
        public var env: [String: String]
        public var dllOverrides: [String: String]
        public var launcher: GameLauncher
        /// 쓰는 레시피와 켜는 방법. 레시피의 값은 넣지 않음
        public var recipe: RecipeState.Entry?

        public init(id: String, title: String? = nil, bottle: String, exe: String, args: [String] = [], env: [String: String] = [:], dllOverrides: [String: String] = [:], launcher: GameLauncher = .wine, recipe: RecipeState.Entry? = nil) {
            self.recipe = recipe
            self.launcher = launcher
            self.id = id
            self.title = title
            self.bottle = bottle
            self.exe = exe
            self.args = args
            self.env = env
            self.dllOverrides = dllOverrides
        }

        enum CodingKeys: String, CodingKey { case id, title, bottle, exe, args, env, dllOverrides, launcher, recipe }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            title = try c.decodeIfPresent(String.self, forKey: .title)
            bottle = try c.decode(String.self, forKey: .bottle)
            exe = try c.decode(String.self, forKey: .exe)
            args = try c.decodeIfPresent([String].self, forKey: .args) ?? []
            env = try c.decodeIfPresent([String: String].self, forKey: .env) ?? [:]
            dllOverrides = try c.decodeIfPresent([String: String].self, forKey: .dllOverrides) ?? [:]
            launcher = try c.decodeIfPresent(GameLauncher.self, forKey: .launcher) ?? .wine
            recipe = try c.decodeIfPresent(RecipeState.Entry.self, forKey: .recipe)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .id)
            try c.encode(title, forKey: .title)
            try c.encode(bottle, forKey: .bottle)
            try c.encode(exe, forKey: .exe)
            try c.encode(args, forKey: .args)
            try c.encode(env, forKey: .env)
            try c.encode(dllOverrides, forKey: .dllOverrides)
            if launcher != .wine { try c.encode(launcher, forKey: .launcher) }
            try c.encodeIfPresent(recipe, forKey: .recipe)
        }
    }

    public var version: Int
    public var defaultRuntime: RuntimeRef?
    /// 설치할 런타임 (기본 런타임과 보틀이 직접 지정한 런타임)
    public var runtimes: [RuntimeRef]
    public var bottles: [BottleSetup]
    public var games: [GameSetup]

    public init(version: Int = 1, defaultRuntime: RuntimeRef? = nil, runtimes: [RuntimeRef] = [], bottles: [BottleSetup] = [], games: [GameSetup] = []) {
        self.version = version
        self.defaultRuntime = defaultRuntime
        self.runtimes = runtimes
        self.bottles = bottles
        self.games = games
    }

    enum CodingKeys: String, CodingKey { case version, defaultRuntime, runtimes, bottles, games }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        defaultRuntime = try c.decodeIfPresent(RuntimeRef.self, forKey: .defaultRuntime)
        runtimes = try c.decodeIfPresent([RuntimeRef].self, forKey: .runtimes) ?? []
        bottles = try c.decodeIfPresent([BottleSetup].self, forKey: .bottles) ?? []
        games = try c.decodeIfPresent([GameSetup].self, forKey: .games) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(defaultRuntime, forKey: .defaultRuntime)
        try c.encode(runtimes, forKey: .runtimes)
        try c.encode(bottles, forKey: .bottles)
        try c.encode(games, forKey: .games)
    }

    /// "staging-11.23" → (staging, 11.23)
    public static func parseRuntimeID(_ id: String) -> RuntimeRef? {
        guard let dash = id.firstIndex(of: "-"),
              let flavor = WineFlavor(rawValue: String(id[..<dash])) else { return nil }
        let version = String(id[id.index(after: dash)...])
        return version.isEmpty ? nil : RuntimeRef(flavor: flavor, version: version)
    }
}

/// `tequila init`이 진행 상황을 알리는 통로.
public struct SetupObserver: Sendable {
    public var log: @Sendable (String) -> Void
    public var warning: @Sendable (String) -> Void
    public var runtime: @Sendable (InstallEvent) -> Void
    public var renderer: @Sendable (RendererEvent) -> Void

    public init(
        log: @escaping @Sendable (String) -> Void = { _ in },
        warning: @escaping @Sendable (String) -> Void = { _ in },
        runtime: @escaping @Sendable (InstallEvent) -> Void = { _ in },
        renderer: @escaping @Sendable (RendererEvent) -> Void = { _ in }
    ) {
        self.log = log
        self.warning = warning
        self.runtime = runtime
        self.renderer = renderer
    }
}

public final class SetupManager: Sendable {
    let paths: Paths
    let runner: any ProcessRunner
    let github: GitHubReleaseClient

    public init(paths: Paths, runner: any ProcessRunner, github: GitHubReleaseClient = GitHubReleaseClient()) {
        self.paths = paths
        self.runner = runner
        self.github = github
    }

    // MARK: - 내보내기

    /// 이 기기의 현재 상태를 설정 파일 형태로 만듦
    public func snapshot() throws -> SetupFile {
        let runtimes = RuntimeStore(paths: paths)
        let bottles = BottleStore(paths: paths).all()
        let fonts = FontManager(paths: paths, runner: runner)
        let webView2 = WebView2Installer(paths: paths, runner: runner)

        var refs: [SetupFile.RuntimeRef] = []
        func addRuntime(_ id: String) {
            guard let info = try? runtimes.runtime(id) else { return }
            let ref = SetupFile.RuntimeRef(flavor: info.flavor, version: info.version)
            if !refs.contains(ref) { refs.append(ref) }
        }
        let defaultID = runtimes.defaultRuntimeID()
        if let defaultID { addRuntime(defaultID) }
        for b in bottles { if let id = b.runtime { addRuntime(id) } }

        let bottleSetups = bottles.map { b in
            SetupFile.BottleSetup(
                name: b.name,
                runtime: b.runtime,
                locale: b.locale,
                renderer: b.renderer,
                dxvkVersion: b.renderer == .dxvk ? b.dxvkVersion : nil,
                env: b.env,
                dllOverrides: b.dllOverrides,
                japaneseFonts: ((try? fonts.currentReplacements(bottle: b.name)) ?? [:])["MS Gothic"] != nil,
                mesa: b.mesaVersion != nil,
                webView2: webView2.installedVersion(bottle: b.name) != nil
            )
        }
        let home = paths.userHome.path
        // 깨진 상태 파일로 내보내면 옮긴 맥에서 레시피가 빠짐. 던져서 옛 설정 파일을 남김
        let recipes = try RecipeStateStore(paths: paths).load().games
        let games = try GameStore(paths: paths).all().map { g in
            SetupFile.GameSetup(
                id: g.id, title: g.title, bottle: g.bottle, exe: HomePath.abbreviate(g.exe, home: home),
                args: g.args, env: g.env, dllOverrides: g.dllOverrides, launcher: g.launcher, recipe: recipes[g.id]
            )
        }
        return SetupFile(
            defaultRuntime: defaultID.flatMap { id in (try? runtimes.runtime(id)).map { SetupFile.RuntimeRef(flavor: $0.flavor, version: $0.version) } },
            runtimes: refs,
            bottles: bottleSetups,
            games: games
        )
    }

    /// 설정 파일로 씀. 기본 위치는 게임 폴더의 tequila-setup.json.
    @discardableResult
    public func export(to url: URL? = nil) throws -> URL {
        let target = url ?? paths.setupFile
        if url == nil { try paths.ensureGamesDir() }
        // 레지스트리 세이브도 세이브 폴더에 최신으로 맞춤
        let saves = SaveManager(paths: paths)
        for bottle in BottleStore(paths: paths).all() {
            try saves.exportRegistry(bottle: bottle.name)
        }
        try JSONFile.write(try snapshot(), to: target)
        return target
    }

    /// autoExport가 켜진 기기에서만 설정 파일을 갱신함
    public func autoExportIfEnabled() throws {
        guard (try? Settings.load(paths))?.autoExport == true else { return }
        try export()
    }

    public func setAutoExport(_ on: Bool) throws {
        var settings = try Settings.load(paths)
        settings.autoExport = on
        try settings.save(paths)
    }

    public func load(_ url: URL) throws -> SetupFile {
        let setup = try JSONFile.read(SetupFile.self, from: url)
        guard setup.version == 1 else {
            throw TequilaError.user(L("지원하지 않는 설정 파일 버전입니다: \(setup.version) (\(url.path))"))
        }
        return setup
    }

    // MARK: - 적용

    public struct Report: Sendable, Equatable {
        public var installedRuntimes: [String] = []
        public var createdBottles: [String] = []
        public var updatedBottles: [String] = []
        public var addedGames: [String] = []
        public var updatedGames: [String] = []
        /// 레지스트리 세이브를 가져온 보틀
        public var restoredRegistry: [String] = []
        /// 이 기기에 실행 파일이 없는 게임
        public var missingGameFiles: [String] = []
        /// 새로 설치한 맥용 NW.js 버전
        public var installedNWJS: String?
    }

    /// 설정 파일 내용을 이 기기에 적용함. 이미 있는 것은 건너뛰거나 설정만 맞춤 (여러 번 실행해도 안전).
    @discardableResult
    public func apply(_ setup: SetupFile?, observer: SetupObserver = SetupObserver()) throws -> Report {
        var report = Report()
        try FileManager.default.createDirectory(at: paths.home, withIntermediateDirectories: true)
        try paths.ensureGamesDir()

        // 1. 런타임
        let runtimeManager = RuntimeManager(paths: paths, runner: runner, github: github)
        let store = runtimeManager.store
        var wanted = setup?.runtimes ?? []
        if let def = setup?.defaultRuntime, !wanted.contains(def) { wanted.insert(def, at: 0) }
        if wanted.isEmpty && store.installed().isEmpty {
            observer.log(L("런타임이 없어 검증한 wine-staging \(Pinned.wineStaging)을 설치합니다"))
            let info = try runtimeManager.install(version: nil, flavor: .staging, events: observer.runtime)
            report.installedRuntimes.append(info.id)
        }
        for ref in wanted where !store.isInstalled(ref.id) {
            observer.log(L("런타임 \(ref.id) 설치"))
            try runtimeManager.install(version: ref.version, flavor: ref.flavor, events: observer.runtime)
            report.installedRuntimes.append(ref.id)
        }
        if let def = setup?.defaultRuntime, store.defaultRuntimeID() != def.id {
            try store.setDefault(def.id)
            observer.log(L("기본 런타임: \(def.id)"))
        }

        // 2. 보틀
        let bottles = BottleManager(paths: paths, runner: runner)
        let renderer = RendererManager(paths: paths, runner: runner, github: github)
        let fonts = FontManager(paths: paths, runner: runner)
        for b in setup?.bottles ?? [] {
            var config: BottleConfig
            if bottles.store.exists(b.name) {
                config = try bottles.store.load(b.name)
                let before = config
                config.runtime = b.runtime
                config.locale = b.locale
                config.env = b.env
                config.dllOverrides = b.dllOverrides
                if config != before {
                    try bottles.store.save(config)
                    report.updatedBottles.append(b.name)
                    observer.log(L("보틀 \(b.name): 설정 갱신"))
                }
                if !FileOps.isDirectory(paths.prefixDir(b.name)) {
                    observer.log(L("보틀 \(b.name): prefix가 없어 다시 만듭니다"))
                    try bottles.initializePrefix(config)
                }
            } else {
                observer.log(L("보틀 \(b.name) 생성 (wineboot --init)…"))
                config = try bottles.create(name: b.name, runtime: b.runtime, locale: b.locale, attachSaves: false) // 세이브는 아래에서
                config.env = b.env
                config.dllOverrides = b.dllOverrides
                try bottles.store.save(config)
                report.createdBottles.append(b.name)
            }

            let needsDXVK = b.renderer == .dxvk && (config.renderer != .dxvk || (b.dxvkVersion != nil && config.dxvkVersion != b.dxvkVersion))
            if needsDXVK {
                observer.log(L("보틀 \(b.name): 렌더러 dxvk"))
                try renderer.switchRenderer(bottle: b.name, to: .dxvk, dxvkVersion: b.dxvkVersion, events: observer.renderer)
            } else if b.renderer != .dxvk && config.renderer != b.renderer {
                observer.log(L("보틀 \(b.name): 렌더러 \(b.renderer.rawValue)"))
                try renderer.switchRenderer(bottle: b.name, to: b.renderer, events: observer.renderer)
            }

            let hasFonts = ((try? fonts.currentReplacements(bottle: b.name)) ?? [:])["MS Gothic"] != nil
            if b.japaneseFonts && !hasFonts {
                observer.log(L("보틀 \(b.name): 일본어 폰트 치환"))
                try fonts.applyJapaneseReplacements(bottle: b.name)
            }

            if b.mesa && (try? bottles.store.load(b.name))?.mesaVersion == nil {
                observer.log(L("보틀 \(b.name): OpenGL을 Mesa(zink)로"))
                try MesaManager(paths: paths, runner: runner, github: github).enable(bottle: b.name, events: observer.renderer)
            }
            let webView2 = WebView2Installer(paths: paths, runner: runner)
            if b.webView2 && webView2.installedVersion(bottle: b.name) == nil {
                observer.log(L("보틀 \(b.name): WebView2 설치 (인터넷에서 수백 MB를 받습니다)"))
                let version = try webView2.install(bottle: b.name)
                observer.log(L("보틀 \(b.name): WebView2 \(version)"))
            }

            // 세이브: ~/games/saves/<보틀> 연결, 레지스트리 세이브 가져오기
            do {
                let saves = try bottles.attachSaves(b.name)
                if !saves.links.moved.isEmpty {
                    observer.log(L("보틀 \(b.name): \(saves.links.moved.joined(separator: ", "))를 세이브 폴더로 옮김"))
                }
                for conflict in saves.links.conflicts {
                    observer.warning(L("보틀 \(b.name): 세이브 폴더에 이미 있어 prefix 쪽을 휴지통으로 보냄 (\(conflict))"))
                }
                if !saves.registry.isEmpty {
                    observer.log(L("보틀 \(b.name): 레지스트리 세이브 \(saves.registry.count)개 키 가져옴"))
                    report.restoredRegistry.append(b.name)
                }
            } catch {
                observer.warning(L("보틀 \(b.name): 세이브 연결 실패: \(error.localizedDescription)"))
            }
        }

        // 3. 게임
        let games = GameStore(paths: paths)
        var profiles = try games.all()
        let home = paths.userHome.path
        for g in setup?.games ?? [] {
            try Identifier.validate(g.id, kind: L("게임"))
            if !bottles.store.exists(g.bottle) {
                observer.warning(L("게임 \(g.id): 보틀 \(g.bottle)이(가) 설정 파일에 없어 건너뜁니다"))
                continue
            }
            if let idx = profiles.firstIndex(where: { $0.id == g.id }) {
                var before = profiles[idx]
                before.exe = HomePath.abbreviate(before.exe, home: home)
                var p = before
                p.title = g.title
                p.bottle = g.bottle
                p.exe = HomePath.abbreviate(g.exe, home: home)
                p.args = g.args
                p.env = g.env
                p.dllOverrides = g.dllOverrides
                p.launcher = g.launcher
                if before != p {
                    profiles[idx] = p
                    report.updatedGames.append(g.id)
                }
            } else {
                profiles.append(GameProfile(id: g.id, title: g.title, bottle: g.bottle, exe: g.exe, args: g.args, env: g.env, dllOverrides: g.dllOverrides, launcher: g.launcher))
                report.addedGames.append(g.id)
            }
            if !ExecutableTarget.isWindowsPath(g.exe) && !FileOps.exists(URL(fileURLWithPath: HomePath.expand(g.exe, home: home))) {
                report.missingGameFiles.append(g.id)
                observer.warning(L("게임 \(g.id): 실행 파일이 이 기기에 없습니다 (\(g.exe))"))
            }
        }
        try games.save(profiles)
        // 레시피를 쓰던 게임은 레시피를 잇고, 옛 설정 파일에 든 같은 값(다른 맥의 경로 포함)은 뺌
        let applied = (setup?.games ?? []).filter { bottles.store.exists($0.bottle) }
        try RecipeStateStore(paths: paths).update { state in
            for g in applied { if let recipe = g.recipe { state.games[g.id] = recipe } }
        }
        try RecipeSync(paths: paths).stripEqualValues(applied.map(\.id))

        // 4. 맥용 NW.js (NW.js로 실행하는 게임이 있을 때만)
        if profiles.contains(where: { $0.launcher == .nwjs }) {
            let nwjs = NWJSManager(paths: paths, runner: runner)
            if nwjs.installedVersions().isEmpty {
                observer.log(L("NW.js로 실행하는 게임이 있어 맥용 NW.js를 설치합니다"))
                do {
                    report.installedNWJS = try nwjs.install(version: nil, log: observer.log)
                } catch {
                    observer.warning(L("맥용 NW.js 설치 실패: \(error.localizedDescription), 나중에 `tequila nwjs install`"))
                }
            }
        }
        return report
    }
}
