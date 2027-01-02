import AppKit
import Foundation
import TequilaKit

/// Steam 게임 하나를 받는 작업의 상태
struct SteamDownload: Identifiable {
    let appid: Int
    var id: Int { appid }
    var name: String
    let account: String
    /// 받은 뒤 등록할 보틀. nil이면 받기만 함
    let bottle: String?
    let validate: Bool
    var target: URL?
    var isUpdate = false
    var lines: [String] = []
    var progress: SteamProgress?
    var running = true
    var failure: String?
    /// 비밀번호·Steam Guard가 필요해 멈췄음 (터미널에서 로그인 후 다시 받기)
    var loginNeeded: String?
    var cancelled = false
    /// 끝났을 때 보여 줄 결과
    var result: String?
    var gameID: String?
    var log: URL?

    var statusText: String {
        if running { return progress.map { "\($0.stateText) \(Int($0.fraction * 100))%" } ?? L("준비 중") }
        if loginNeeded != nil { return L("로그인 필요") }
        if cancelled { return L("취소됨") }
        if failure != nil { return L("실패") }
        return L("완료")
    }
}

/// 백그라운드 받기에서 메인 스레드로 상태를 보냄
private final class DownloadReporter: Sendable {
    let appid: Int
    let library: Library
    init(appid: Int, library: Library) {
        self.appid = appid
        self.library = library
    }

    func update(_ change: @escaping @MainActor (inout SteamDownload) -> Void) {
        let appid = appid, library = library
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard var d = library.downloads[appid] else { return }
                change(&d)
                library.downloads[appid] = d
            }
        }
    }

    func log(_ line: String) {
        update { d in
            d.lines.append(line)
            if d.lines.count > 300 { d.lines.removeFirst(d.lines.count - 300) }
        }
    }

    func line(_ line: String) {
        if let progress = SteamCMD.parseProgress(line) {
            update { $0.progress = progress }
        } else {
            log(line)
        }
    }
}

extension Library {
    var steam: SteamCMD { SteamCMD(paths: paths, runner: runner) }
    var isDownloading: Bool { downloads.values.contains { $0.running } }

    func savedSteamAccount() -> String? { (try? Settings.load(paths))?.steamAccount }

    /// 상점 정보와 받을 폴더를 미리 봄 (네트워크)
    func steamPlan(appid: Int) async -> Result<SteamDownloadPlan, Error> {
        let steam = steam
        return await Task.detached { Result { try steam.plan(appid: appid) } }.value
    }

    func startSteamDownload(appid: Int, account: String, bottle: String?, validate: Bool, name: String? = nil) throws {
        try SteamCMD.validateAccount(account)
        guard !isDownloading else { throw TequilaError.user(L("다른 게임을 받는 중입니다. 끝난 뒤에 받으세요")) }
        if let bottle, self.bottle(bottle) == nil { throw TequilaError.user(L("보틀이 없습니다: \(bottle)")) }
        var settings = try Settings.load(paths)
        if settings.steamAccount != account {
            settings.steamAccount = account
            try settings.save(paths)
            syncSetup()
        }

        downloads[appid] = SteamDownload(appid: appid, name: name ?? L("앱 \(appid)"), account: account, bottle: bottle, validate: validate)
        let cancel = SteamCancel()
        steamCancels[appid] = cancel
        let reporter = DownloadReporter(appid: appid, library: self)
        let steam = steam, paths = paths
        Task.detached {
            do {
                if !steam.isInstalled {
                    reporter.log(L("steamcmd를 받습니다"))
                    try steam.install { reporter.log($0) }
                }
                let plan = try steam.plan(appid: appid)
                let log = paths.steamcmdDir.appendingPathComponent("tequila-get-\(appid).log")
                reporter.update { d in
                    d.name = plan.displayName
                    d.target = plan.target
                    d.isUpdate = plan.isUpdate
                    d.log = log
                }
                if let info = plan.info, !info.windows { reporter.log(L("상점 정보에 윈도우 버전이 없습니다")) }
                let args = SteamCMD.appUpdateArguments(appid: appid, installDir: plan.target, account: account, validate: validate)
                let outcome = try steam.runLogged(args, log: log, cancel: cancel, onLine: reporter.line)
                let finished = Self.finishSteamDownload(steam: steam, plan: plan, outcome: outcome, bottle: bottle)
                reporter.update { d in
                    d.running = false
                    finished(&d)
                }
            } catch {
                let message = (error as? TequilaError)?.message ?? error.localizedDescription
                reporter.update { d in
                    d.running = false
                    d.failure = message
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.steamCancels[appid] = nil
                    self.syncSetup()
                    self.reload()
                }
            }
        }
    }

    /// steamcmd가 끝난 뒤의 처리 (백그라운드). 상태에 적용할 변경을 돌려줌
    nonisolated private static func finishSteamDownload(
        steam: SteamCMD, plan: SteamDownloadPlan, outcome: SteamRunResult, bottle: String?
    ) -> @MainActor (inout SteamDownload) -> Void {
        switch outcome {
        case .needsLogin(let problem):
            return { $0.loginNeeded = problem }
        case .cancelled:
            return { $0.cancelled = true }
        case .exited(let code):
            let (dir, installed) = steam.finishDownload(plan)
            guard let manifest = installed else {
                return { d in
                    let detail = SteamCMD.lastError(in: d.lines).map { "\n\($0)" } ?? ""
                    d.failure = L("받기를 마치지 못했습니다 (steamcmd 종료 코드 \(code))\(detail)")
                }
            }
            let title = manifest.name ?? plan.info?.name ?? dir.lastPathComponent
            let build = manifest.buildID.map { L(" (빌드 \($0))") } ?? ""
            guard let bottle else {
                return { d in d.target = dir; d.name = title; d.result = L("받기 완료\(build)") }
            }
            let message: String
            var gameID: String?
            do {
                switch try steam.register(dir: dir, title: title, bottle: bottle, id: nil, appid: plan.appid) {
                case .existing(let game):
                    message = L("받기 완료\(build). 이미 등록된 게임입니다: \(game.displayTitle)")
                    gameID = game.id
                case .added(let game):
                    message = L("받기 완료\(build). \(bottle) 보틀에 등록했습니다: \(game.displayTitle)")
                    gameID = game.id
                case .noExecutable:
                    message = L("받기 완료\(build). 실행 파일(.exe)을 찾지 못해 등록하지 않았습니다. 게임 추가로 직접 등록하세요")
                case .ambiguous(let candidates):
                    message = L("받기 완료\(build). 실행 파일 후보가 여러 개라 등록하지 않았습니다. 게임 추가로 직접 고르세요:\n")
                        + candidates.joined(separator: "\n")
                }
            } catch {
                message = L("받기 완료\(build). 등록 실패: \((error as? TequilaError)?.message ?? error.localizedDescription)")
            }
            return { [gameID] d in
                d.target = dir
                d.name = title
                d.result = message
                d.gameID = gameID
            }
        }
    }

    func cancelSteamDownload(_ appid: Int) { steamCancels[appid]?.cancel() }

    func retrySteamDownload(_ appid: Int) {
        guard let d = downloads[appid], !d.running else { return }
        do {
            try startSteamDownload(appid: appid, account: d.account, bottle: d.bottle, validate: d.validate, name: d.name)
        } catch {
            report(error)
        }
    }

    func dismissDownload(_ appid: Int) {
        guard downloads[appid]?.running == false else { return }
        downloads[appid] = nil
    }

    /// 터미널을 열어 사용자가 직접 로그인하게 함 (비밀번호·Steam Guard는 앱을 거치지 않음)
    func openSteamLogin(account: String) {
        let steam = steam, paths = paths
        Task.detached {
            do {
                if !steam.isInstalled { try steam.install() }
                let script = paths.tmpDir.appendingPathComponent("steam-login.command")
                try FileManager.default.createDirectory(at: paths.tmpDir, withIntermediateDirectories: true)
                try Data(steam.loginScript(account: account).utf8).write(to: script)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
                let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
                try await NSWorkspace.shared.open([script], withApplicationAt: terminal, configuration: .init())
            } catch {
                await self.report(error)
            }
        }
    }
}
