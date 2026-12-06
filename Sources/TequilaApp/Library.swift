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
    case addGame, createBottle, steamGet, addArchive, importTransfer
    var id: String { rawValue }
}

/// 끝난 실행의 결과 (상세 화면에 보여 준다)
struct FinishedRun {
    let exitCode: Int32
    let notes: [String]
    let endedAt: Date
}

/// 앱 전체 상태. games.json, bottles/를 읽고 TequilaKit으로 실행한다 (CLI와 같은 데이터).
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
    /// 열려 있는 시트 (메뉴 막대 명령에서도 연다)
    var sheet: AppSheet?
    /// 끌어다 놓거나 고른 파일 (시트가 열리면서 가져간다)
    var pendingArchive: URL?
    var pendingExe: URL?
    var pendingImport: URL?
    /// appid → Steam 받기 진행 상태
    var downloads: [Int: SteamDownload] = [:]
    @ObservationIgnored var steamCancels: [Int: SteamCancel] = [:]

    init() {
        paths = Paths.resolve()
        runner = LiveProcessRunner(scratchDirectory: paths.tmpDir)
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

    /// CLI처럼 설정이 바뀌면 tequila-setup.json을 갱신한다 (켜져 있을 때만)
    func syncSetup() {
        try? SetupManager(paths: paths, runner: runner).autoExportIfEnabled()
    }

    // MARK: 실행

    func play(_ game: GameProfile) {
        guard running[game.id] == nil else { return }
        do {
            // 앱을 꺼도 게임은 계속 돌도록 새 세션으로 띄운다
            let launch = try GameLaunch.start(game, paths: paths, runner: runner, options: .init(detach: true))
            running[game.id] = RunningGame(id: game.id, launch: launch, startedAt: Date())
            lastRun[game.id] = nil
            if !launch.warnings.isEmpty { errorMessage = launch.warnings.joined(separator: "\n") }
            reload()
            Task.detached { [launch] in
                let code = launch.handle.wait()
                let notes = launch.finish(exitCode: code)
                await self.finished(game.id, code: code, notes: notes)
            }
        } catch {
            report(error)
        }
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
        // 제목·exe 이름이 일본어뿐이면 id 재료가 없으니 게임 폴더(~/games) 아래 상위 폴더 이름(RJ01234567 등)까지 본다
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
