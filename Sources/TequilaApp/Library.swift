import AppKit
import Foundation
import Observation
import TequilaKit

/// 실행 중인 게임 하나
struct RunningGame: Identifiable {
    let id: String
    let launch: GameLaunch
    let startedAt: Date
    var stopping = false
}

enum AppSheet: String, Identifiable {
    case addGame, createBottle, steamGet, addArchive, importTransfer, firstRun
    var id: String { rawValue }
}

/// 끝난 실행의 결과 (상세 화면에 보여 줌)
struct FinishedRun {
    let exitCode: Int32
    let notes: [String]
    let endedAt: Date
}

/// 앱 전체 상태. games.json, bottles/를 읽고 TequilaKit으로 실행함 (CLI와 같은 데이터).
@MainActor @Observable
final class Library {
    let paths: Paths
    let runner: LiveProcessRunner

    private(set) var games: [GameProfile] = []
    private(set) var bottles: [BottleConfig] = []
    private(set) var running: [String: RunningGame] = [:]
    private(set) var lastRun: [String: FinishedRun] = [:]
    private(set) var runtimes: [RuntimeInfo] = []
    private(set) var defaultRuntimeID: String?
    /// 보틀 이름 → 진행 중이거나 실패한 작업
    var busy: [String: BusyTask] = [:]
    var errorMessage: String?
    /// 열려 있는 시트 (메뉴 막대 명령에서도 열기)
    var sheet: AppSheet?
    /// 끌어다 놓거나 고른 파일 (시트가 열리면서 가져감)
    var pendingArchive: URL?
    var pendingExe: URL?
    var pendingImport: URL?
    /// 게임 id → Steam 클라이언트 로그인을 기다리는 중인 상태 문구
    private(set) var steamWaits: [String: String] = [:]
    @ObservationIgnored private var steamWaitCancels: [String: SteamCancel] = [:]
    /// Windows 화면 안의 Tequila 창(게임·보틀 관리): 열려 있는가, 작업 표시줄로 내렸는가, 고른 항목
    var managerOpen = false
    var managerMinimized = false
    var managerSelection: SidebarItem?
    /// Tequila 창을 앞으로 불러 달라는 요청이 있을 때마다 늘어남 (Windows 화면이 맨 앞에 그림)
    private(set) var managerRaises = 0
    /// Windows 화면이 보여 줄 Steam 보틀 (nil이면 Steam이 있는 첫 보틀)
    var steamViewerBottle: String?
    /// Steam을 다시 켜는 중인 보틀 (창 보기를 켜려고)
    var steamRestarting: Set<String> = []
    /// appid → Steam 받기 진행 상태
    var downloads: [Int: SteamDownload] = [:]
    @ObservationIgnored var steamCancels: [Int: SteamCancel] = [:]
    /// 앱에 든 레시피와, 게임마다 쓰는 레시피 (`RecipeActions`)
    private(set) var recipes: [Recipe] = []
    private(set) var recipeState = RecipeState()
    /// 레시피가 있지만 직접 넣은 값이 달라 켜지 않은 게임 → 레시피 id
    var recipeOffers: [String: String] = [:]
    /// Steam이나 클라이언트에서 지워 아이콘을 숨기는 게임
    var uninstalledGames: Set<String> = []
    var recipeSheet: RecipeSheet?
    var fileQuestion: FileQuestion?
    var notices: [DesktopNotice] = []
    /// 준비 중이거나 준비에 실패한 게임
    var preparing: String?
    /// Steam이나 클라이언트를 열기 전에 "나중에"를 고른 게임 (앱을 다시 켤 때까지)
    @ObservationIgnored var postponedGames: Set<String> = []
    @ObservationIgnored var scanningRecipes = false
    @ObservationIgnored var recipeFailure: String?

    /// Windows 화면 안에 Tequila 창을 열어 앞으로. `item`을 주면 그것을 고름
    func showManager(_ item: SidebarItem? = nil) {
        if let item { managerSelection = item }
        managerOpen = true
        managerMinimized = false
        managerRaises += 1
    }

    init() {
        paths = Paths.resolve()
        runner = LiveProcessRunner(scratchDirectory: paths.tmpDir)
        // Windows 화면의 Steam을 Dock 아이콘 없이 켜는 라이브러리를 데이터 폴더에 둠 (CLI로 켠 Steam도 쓰게)
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("lib/\(SteamNoDock.fileName)"), FileOps.exists(bundled) {
            _ = try? SteamNoDock.install(from: bundled, paths: paths)
        }
        // DirectX 12 게임용 중계 Vulkan 드라이버
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("lib/\(VulkanShim.fileName)"), FileOps.exists(bundled) {
            _ = try? VulkanShim.install(from: bundled, paths: paths)
        }
        // 확인된 게임 설정. CLI도 데이터 폴더의 것을 읽음
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("recipes"), FileOps.exists(bundled) {
            _ = try? RecipeStore.install(from: bundled, paths: paths)
        }
        reload()
    }

    var home: String { paths.userHome.path }

    func reload() {
        do {
            games = try GameStore(paths: paths).all().sorted {
                $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending
            }
        } catch {
            report(error)
        }
        bottles = BottleStore(paths: paths).all().sorted { $0.name < $1.name }
        recipes = RecipeStore(paths: paths).load().recipes
        // 읽을 수 없으면 켤 때 GameLaunch가 알림
        recipeState = (try? RecipeStateStore(paths: paths).load()) ?? RecipeState()
        let store = RuntimeStore(paths: paths)
        runtimes = store.installed().sorted { $0.id < $1.id }
        defaultRuntimeID = store.defaultRuntimeID()
    }

    func game(_ id: String) -> GameProfile? { games.first { $0.id == id } }
    func bottle(_ name: String) -> BottleConfig? { bottles.first { $0.name == name } }
    func games(in bottle: String) -> [GameProfile] { games.filter { $0.bottle == bottle } }

    func report(_ error: Error) {
        errorMessage = (error as? TequilaError)?.message ?? error.localizedDescription
    }

    /// CLI처럼 설정이 바뀌면 tequila-setup.json을 갱신함 (켜져 있을 때만)
    func syncSetup() {
        try? SetupManager(paths: paths, runner: runner).autoExportIfEnabled()
    }

    // MARK: 실행

    func play(_ game: GameProfile) {
        guard running[game.id] == nil, steamWaits[game.id] == nil else { return }
        // 앱이 켜져 있는 동안 CLI로 바꾼 프로필(환경변수 등)이 빠지지 않게 저장된 것을 다시 읽음
        reload()
        let game = self.game(game.id) ?? game
        do {
            guard try recipeAllowsPlaying(game) else { return }
            // SteamAPI 게임은 Steam 클라이언트 로그인이 끝난 뒤에 켜야 붙음
            if try LaunchTarget.resolve(game, among: games, paths: paths, runner: runner).waitsForSteam {
                playAfterSteam(game)
            } else {
                launch(game)
            }
        } catch {
            report(error)
        }
    }

    private func launch(_ game: GameProfile) {
        do {
            let target = try LaunchTarget.resolve(game, among: games, paths: paths, runner: runner)
            // 앱을 꺼도 게임은 계속 돌도록 새 세션으로 띄움
            let launch = try GameLaunch.start(target.profile, paths: paths, runner: runner, options: .init(extraEnv: target.extraEnv, detach: true))
            if target.profile.id == game.id {
                track(game, launch)
            } else {
                // Steam이나 클라이언트가 켜는 게임: 여기서 켠 것은 게임이 아니라 실행 중으로 볼 수 없음
                try? GameStore(paths: paths).markPlayed(game.id)
                notify(DesktopNotice(title: game.displayTitle, text: target.notice ?? L("Steam에서 켜는 중입니다")))
            }
            if !launch.warnings.isEmpty { errorMessage = launch.warnings.joined(separator: "\n") }
            reload()
        } catch {
            report(error)
        }
    }

    func track(_ game: GameProfile, _ launch: GameLaunch) {
        running[game.id] = RunningGame(id: game.id, launch: launch, startedAt: Date())
        lastRun[game.id] = nil
        Task.detached { [launch] in
            let code = launch.handle.wait()
            let notes = launch.finish(exitCode: code)
            await self.finished(game.id, code: code, notes: notes)
        }
    }

    /// Steam이 꺼져 있으면 켜고(등록된 Steam 프로필이면 실행 중으로 보임), 로그인이 끝나면 게임을 켬
    private func playAfterSteam(_ game: GameProfile) {
        let cancel = SteamCancel()
        steamWaitCancels[game.id] = cancel
        steamWaits[game.id] = L("Steam 상태 확인 중")
        let client = SteamClient(bottle: game.bottle, paths: paths, runner: runner)
        let (games, paths, runner) = (games, paths, runner)
        Task.detached {
            do {
                let ready = try client.prepare(
                    among: games, cancel: cancel,
                    start: { steam in
                        let launch = try GameLaunch.start(steam, paths: paths, runner: runner, options: .init(detach: true))
                        Task { @MainActor in
                            if self.game(steam.id) != nil, self.running[steam.id] == nil { self.track(steam, launch) }
                        }
                    },
                    onChange: { status in
                        Task { @MainActor in
                            if self.steamWaitCancels[game.id] === cancel { self.steamWaits[game.id] = status.description }
                        }
                    }
                )
                await self.steamWaitEnded(game, cancel: cancel, launch: ready && !cancel.isCancelled, error: nil)
            } catch {
                await self.steamWaitEnded(game, cancel: cancel, launch: false, error: error)
            }
        }
    }

    private func steamWaitEnded(_ game: GameProfile, cancel: SteamCancel, launch shouldLaunch: Bool, error: Error?) {
        guard steamWaitCancels[game.id] === cancel else { return }
        steamWaitCancels[game.id] = nil
        steamWaits[game.id] = nil
        if let error { report(error) }
        if shouldLaunch, let current = self.game(game.id) { launch(current) }
    }

    func cancelSteamWait(_ id: String) {
        steamWaitCancels[id]?.cancel()
        steamWaitCancels[id] = nil
        steamWaits[id] = nil
    }

    private func finished(_ id: String, code: Int32, notes: [String]) {
        running[id] = nil
        lastRun[id] = FinishedRun(exitCode: code, notes: notes, endedAt: Date())
    }

    /// 한 번 누르면 정상 종료 요청, 이미 요청했으면 강제 종료
    func stop(_ id: String) {
        guard var run = running[id] else { return }
        if run.stopping {
            let launch = run.launch
            Task.detached { launch.forceStop() }
        } else {
            run.launch.interrupt()
            run.stopping = true
            running[id] = run
        }
    }

    // MARK: 게임 편집

    func addGame(exe: URL, title: String, bottle: String) throws -> GameProfile {
        let profiles = try GameStore(paths: paths).all()
        // 제목·exe 이름이 일본어뿐이면 id 재료가 없으니 게임 폴더(~/games) 아래 상위 폴더 이름(RJ01234567 등)까지 봄
        var folders: [String] = []
        var dir = exe.deletingLastPathComponent().standardizedFileURL
        let games = paths.gamesDir.standardizedFileURL.path
        while folders.count < 4, dir.path != games, dir.path != "/" {
            folders.append(dir.lastPathComponent)
            dir = dir.deletingLastPathComponent()
        }
        let id = Identifier.unique(
            from: [title, exe.deletingPathExtension().lastPathComponent] + folders,
            taken: Set(profiles.map(\.id))
        )
        let launcher: GameLauncher = NWJSApp.appDirectory(forExe: exe.path) != nil ? .nwjs : .wine
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        let profile = GameProfile(id: id, title: trimmed.isEmpty ? nil : trimmed, bottle: bottle, exe: exe.path, launcher: launcher)
        try GameStore(paths: paths).add(profile)
        syncSetup()
        reload()
        return try GameStore(paths: paths).get(id)
    }

    func update(_ game: GameProfile) {
        do {
            try GameStore(paths: paths).update(game)
            syncSetup()
            reload()
        } catch {
            report(error)
        }
    }

    func remove(_ id: String) {
        do {
            try GameStore(paths: paths).remove([id])
            syncSetup()
            reload()
        } catch {
            report(error)
        }
    }

    /// exe 옆에 nw.dll·package.json이 있어 맥용 NW.js로 실행할 수 있는지
    func canUseNWJS(_ game: GameProfile) -> Bool {
        NWJSApp.appDirectory(forExe: HomePath.expand(game.exe, home: home)) != nil
    }

    func nwjsInstalled() -> Bool {
        !NWJSManager(paths: paths, runner: runner).installedVersions().isEmpty
    }

    // MARK: 폴더·로그

    func gameFolder(_ game: GameProfile) -> URL? {
        let exe = HomePath.expand(game.exe, home: home)
        guard exe.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: exe).deletingLastPathComponent()
    }

    func logs(_ game: GameProfile) -> [URL] { LogWriter.logs(for: game, paths: paths) }

    func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    func open(_ url: URL) { NSWorkspace.shared.open(url) }

    // MARK: 보틀

    func driveC(_ bottle: String) -> URL { paths.prefixDir(bottle).appendingPathComponent("drive_c", isDirectory: true) }

    func diskUsage(_ bottle: String) async -> Int64 {
        let paths = paths, runner = runner
        return await Task.detached { BottleManager(paths: paths, runner: runner).diskUsage(bottle) }.value
    }

    func runTool(_ tool: WineTool, bottle: String) {
        do {
            let launcher = WineLauncher(paths: paths, runner: runner)
            let prepared = try launcher.prepare(LaunchOptions(bottle: bottle, command: .tool(tool), arguments: [], detach: true))
            _ = try launcher.start(prepared)
        } catch {
            report(error)
        }
    }

    func killBottle(_ bottle: String) {
        guard let config = self.bottle(bottle) else { return }
        let paths = paths, runner = runner
        Task.detached {
            _ = try? BottleManager(paths: paths, runner: runner).killServer(config)
        }
    }
}
