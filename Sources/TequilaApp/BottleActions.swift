import Foundation
import TequilaKit

/// 오래 걸리는 보틀 작업의 진행 상태 (상세 화면·만들기 시트에 보여 줌)
struct BusyTask {
    var title: String
    var lines: [String] = []
    /// 다운로드 진행률. nil이면 막대 없이 돌아가는 표시
    var fraction: Double?
    var failure: String?
    var finished = false
}

/// 백그라운드 작업에서 메인 스레드로 진행 상황을 보냄. DispatchQueue.main은 순서를 지킴
final class TaskReporter: Sendable {
    let key: String
    let library: Library

    init(key: String, library: Library) {
        self.key = key
        self.library = library
    }

    func log(_ line: String) {
        let key = key, library = library
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                library.busy[key]?.lines.append(line)
            }
        }
    }

    func renderer(_ event: RendererEvent) { progress(message: event.message, fraction: event.fraction) }
    func install(_ event: InstallEvent) { progress(message: event.message, fraction: event.fraction) }

    /// fraction이 있으면 진행 막대만, 없으면 막대를 지우고 문구를 덧붙임
    func progress(message: String?, fraction: Double?) {
        let key = key, library = library
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let fraction {
                    library.busy[key]?.fraction = fraction
                } else {
                    library.busy[key]?.fraction = nil
                    if let message { library.busy[key]?.lines.append(message) }
                }
            }
        }
    }
}

extension Library {
    func isBusy(_ bottle: String) -> Bool { busy[bottle].map { !$0.finished } ?? false }
    func hasRunningGames(_ bottle: String) -> Bool { running.values.contains { $0.launch.game.bottle == bottle } }

    /// 보틀 작업을 백그라운드에서 돌림. 성공하면 진행 표시를 지우고(keepOnSuccess면 완료로 남김), 실패하면 남겨 둠
    func runBottleTask(
        _ bottle: String, title: String, keepOnSuccess: Bool = false,
        work: @escaping @Sendable (TaskReporter) throws -> Void,
        completion: @escaping @MainActor (Bool) -> Void = { _ in }
    ) {
        guard !isBusy(bottle) else { return }
        busy[bottle] = BusyTask(title: title)
        let reporter = TaskReporter(key: bottle, library: self)
        Task.detached {
            var failure: String?
            do {
                try work(reporter)
            } catch {
                failure = (error as? TequilaError)?.message ?? error.localizedDescription
            }
            DispatchQueue.main.async { [failure] in
                MainActor.assumeIsolated {
                    if let failure {
                        self.busy[bottle]?.failure = failure
                        self.busy[bottle]?.finished = true
                    } else if keepOnSuccess {
                        self.busy[bottle]?.finished = true
                        self.busy[bottle]?.fraction = nil
                    } else {
                        self.busy[bottle] = nil
                    }
                    self.syncSetup()
                    self.reload()
                    completion(failure == nil)
                }
            }
        }
    }

    func dismissTask(_ bottle: String) { busy[bottle] = nil }

    // MARK: 만들기·설정

    func createBottle(name: String, runtime: String?, locale: String?, renderer: Renderer, japaneseFonts: Bool,
                      completion: @escaping @MainActor (Bool) -> Void) throws {
        try Identifier.validate(name, kind: L("보틀"))
        guard !BottleStore(paths: paths).exists(name) else { throw TequilaError.user(L("이미 있는 보틀입니다: \(name)")) }
        let paths = paths, runner = runner
        runBottleTask(name, title: L("보틀 만드는 중"), work: { r in
            try BottleOperations(paths: paths, runner: runner).create(
                name: name, runtime: runtime, locale: locale, renderer: renderer, japaneseFonts: japaneseFonts,
                log: r.log, rendererEvents: r.renderer
            )
        }, completion: completion)
    }

    /// 보틀 설정의 런타임 값(nil이면 기본 런타임)의 종류. 설치돼 있지 않으면 nil
    func runtimeFlavor(_ runtimeID: String?) -> WineFlavor? {
        let id = runtimeID ?? defaultRuntimeID
        return runtimes.first { $0.id == id }?.flavor
    }

    func switchRenderer(_ bottle: String, to renderer: Renderer) {
        guard self.bottle(bottle)?.renderer != renderer else { return }
        let paths = paths, runner = runner
        runBottleTask(bottle, title: L("\(renderer.displayName)(으)로 바꾸는 중")) { r in
            let config = try RendererManager(paths: paths, runner: runner).switchRenderer(bottle: bottle, to: renderer, events: r.renderer)
            let overrides = RendererOverrides.overrides(for: config)
            r.log(L("오버라이드: \(overrides.isEmpty ? L("(없음)") : DllOverrides.serialize(overrides))"))
        }
    }

    /// OpenGL을 Mesa(zink)로 / Wine 기본으로
    func setMesa(_ bottle: String, enabled: Bool) {
        guard (self.bottle(bottle)?.mesaVersion != nil) != enabled else { return }
        let paths = paths, runner = runner
        runBottleTask(bottle, title: enabled ? L("OpenGL을 Mesa로 바꾸는 중") : L("OpenGL을 Wine 기본으로 되돌리는 중")) { r in
            let manager = MesaManager(paths: paths, runner: runner)
            if enabled {
                try manager.enable(bottle: bottle, events: r.renderer)
            } else {
                try manager.disable(bottle: bottle, events: r.renderer)
            }
        }
    }

    func setCrashDialog(_ bottle: String, shown: Bool) {
        let paths = paths, runner = runner
        runBottleTask(bottle, title: shown ? L("크래시 대화상자 켜는 중") : L("크래시 대화상자 끄는 중")) { _ in
            try CrashDialogSetting(paths: paths, runner: runner).set(bottle: bottle, shown: shown)
        }
    }

    func crashDialogShown(_ bottle: String) async -> Bool {
        let paths = paths, runner = runner
        return await Task.detached { CrashDialogSetting(paths: paths, runner: runner).isShown(bottle: bottle) }.value
    }

    func installWebView2(_ bottle: String) {
        let paths = paths, runner = runner
        runBottleTask(bottle, title: L("WebView2 설치 중 (몇 분 걸릴 수 있습니다)"), keepOnSuccess: true) { r in
            let version = try WebView2Installer(paths: paths, runner: runner).install(bottle: bottle) { received, total in
                r.progress(message: nil, fraction: total > 0 ? Double(received) / Double(total) : nil)
            }
            r.progress(message: L("WebView2 \(version) 설치 완료"), fraction: nil)
        }
    }

    func webView2Version(_ bottle: String) async -> String? {
        let paths = paths, runner = runner
        return await Task.detached { WebView2Installer(paths: paths, runner: runner).installedVersion(bottle: bottle) }.value
    }

    func setJapaneseFonts(_ bottle: String, enabled: Bool) {
        let paths = paths, runner = runner
        runBottleTask(bottle, title: enabled ? L("일본어 폰트 치환 등록") : L("일본어 폰트 치환 지우기")) { _ in
            try FontManager(paths: paths, runner: runner).applyJapaneseReplacements(bottle: bottle, remove: !enabled)
        }
    }

    func japaneseFontsEnabled(_ bottle: String) async -> Bool {
        let paths = paths, runner = runner
        return await Task.detached {
            !((try? FontManager(paths: paths, runner: runner).currentReplacements(bottle: bottle)) ?? [:]).isEmpty
        }.value
    }

    func setLocale(_ bottle: String, _ locale: String?) {
        guard self.bottle(bottle)?.locale != locale else { return }
        edit(bottle) { $0.locale = locale }
    }

    func setRuntime(_ bottle: String, _ runtime: String?) {
        guard let config = self.bottle(bottle), config.runtime != runtime else { return }
        do {
            try RuntimeStore(paths: paths).checkRuntimeChange(config, to: runtime)
        } catch {
            report(error)
            return
        }
        edit(bottle) { $0.runtime = runtime }
    }

    func setEnv(_ bottle: String, _ env: [String: String]) {
        edit(bottle) { $0.env = env }
    }

    func setDllOverrides(_ bottle: String, _ overrides: [String: String]) {
        edit(bottle) { $0.dllOverrides = overrides }
    }

    private func edit(_ bottle: String, _ change: (inout BottleConfig) -> Void) {
        do {
            let store = BottleStore(paths: paths)
            var config = try store.load(bottle)
            change(&config)
            try store.save(config)
            syncSetup()
            reload()
        } catch {
            report(error)
        }
    }

    // MARK: 초기화·삭제

    func resetBottle(_ bottle: String) {
        let paths = paths, runner = runner
        runBottleTask(bottle, title: L("prefix 초기화 중")) { r in
            try BottleOperations(paths: paths, runner: runner).reset(name: bottle, log: r.log, rendererEvents: r.renderer)
        }
    }

    /// 보틀 폴더를 휴지통으로. removeGames면 이 보틀을 쓰는 게임 프로필도 지움 (게임 파일은 그대로)
    func deleteBottle(_ bottle: String, removeGames: Bool) {
        do {
            let users = games(in: bottle).map(\.id)
            _ = try BottleManager(paths: paths, runner: runner).delete(bottle)
            if removeGames, !users.isEmpty { try GameStore(paths: paths).remove(users) }
            busy[bottle] = nil
            syncSetup()
            reload()
        } catch {
            report(error)
        }
    }
}
