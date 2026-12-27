import Foundation
import SwiftUI
import TequilaKit

/// Steam 창 보기 (`SteamViewer`): 보틀 안 Steam을 원격 디버깅을 켠 채로 켜고 다시 켠다
extension Library {
    /// Windows 화면에서 이 보틀의 Steam을 보인다: Tequila 창은 작업 표시줄로 내린다.
    /// `bottle`이 nil이면 지금 보는 보틀(없으면 Steam이 있는 첫 보틀)
    func openSteamViewer(_ bottle: String?) {
        steamViewerBottle = bottle ?? steamViewerBottle ?? steamBottles.first
        managerMinimized = true
    }

    func steamClient(_ bottle: String) -> SteamClient { SteamClient(bottle: bottle, paths: paths, runner: runner) }

    /// 윈도우용 Steam이 설치된 보틀
    var steamBottles: [String] { bottles.map(\.name).filter { steamClient($0).isInstalled } }

    /// 이 보틀에서 Steam을 켤 때 쓰는 프로필 (등록된 것, 없으면 기본)
    func steamProfile(_ bottle: String) -> GameProfile { steamClient(bottle).launchProfile(among: games) }

    func isSteamViewerEnabled(_ bottle: String) -> Bool {
        SteamViewer.isEnabled(steamProfile(bottle), steamDirectory: steamClient(bottle).directory)
    }

    /// 등록된 Steam 프로필에 창 보기 인자를 넣거나 뺀다. 다음에 Steam을 켤 때부터 적용
    func setSteamViewer(_ bottle: String, enabled: Bool) {
        updateSteamProfile(bottle) { profile in
            // Steam 폴더의 플래그 파일이 남아 있으면 인자를 빼도 포트가 열린다
            if !enabled { try SteamViewer.removeFlagFile(in: steamClient(bottle).directory) }
            return SteamViewer.setEnabled(enabled, on: profile)
        }
    }

    func isSteamSilent(_ bottle: String) -> Bool { SteamClient.isSilent(steamProfile(bottle)) }

    /// Steam을 창 없이(`-silent`) 켤지. 다음에 Steam을 켤 때부터 적용
    func setSteamSilent(_ bottle: String, enabled: Bool) {
        updateSteamProfile(bottle) { $0.settingArgument(SteamClient.silentArgument, enabled) }
    }

    /// 등록된 Steam 프로필을 고친다. 등록된 프로필이 없으면 기본 프로필을 고쳐 새로 등록한다
    private func updateSteamProfile(_ bottle: String, _ change: (GameProfile) throws -> GameProfile) {
        do {
            let store = GameStore(paths: paths)
            let current = steamProfile(bottle)
            let updated = try change(current)
            if game(current.id)?.bottle == bottle {
                try store.update(updated)
            } else {
                var profile = updated
                profile.id = Identifier.unique(from: ["steam", "steam-\(bottle)"], taken: Set(games.map(\.id)))
                try store.add(profile)
            }
            reload()
            syncSetup()
        } catch {
            report(error)
        }
    }

    /// 켜져 있는 Steam의 메인 창을 연다 (`steam://open/main`)
    func openSteamMainWindow(_ bottle: String) {
        do {
            _ = try GameLaunch.start(steamClient(bottle).openMainProfile(among: games), paths: paths, runner: runner, options: .init(detach: true))
        } catch {
            report(error)
        }
    }

    /// Steam을 설치할 보틀: 이미 Steam이 있는 보틀, 없으면 `steam`
    var steamInstallBottle: String { steamBottles.first ?? "steam" }

    /// `steam` 보틀(없으면 DXVK로 새로 만든다)에 윈도우 Steam을 설치하고, 창 보기를 켠 채로 켠다
    func installSteam() {
        guard !runtimes.isEmpty else {
            errorMessage = "Wine 런타임이 없습니다. 처음 설정을 먼저 하세요"
            sheet = .firstRun
            return
        }
        let name = steamInstallBottle
        let exists = BottleStore(paths: paths).exists(name)
        let paths = paths, runner = runner
        runBottleTask(name, title: "Steam 설치 중", work: { r in
            if !exists {
                try BottleOperations(paths: paths, runner: runner).create(
                    name: name, runtime: nil, locale: nil, renderer: .dxvk, log: r.log, rendererEvents: r.renderer
                )
            }
            // Steam이 켜질 때 가끔 죽는 하위 프로세스가 오류 창을 띄우지 않게 (docs/NOTES.md)
            try? CrashDialogSetting(paths: paths, runner: runner).set(bottle: name, shown: false)
            try SteamInstaller(paths: paths, runner: runner).install(bottle: name, log: r.log) { received, total in
                r.progress(message: "SteamSetup.exe 받는 중", fraction: total > 0 ? Double(received) / Double(total) : nil)
            }
        }, completion: { ok in
            guard ok else { return }
            self.setSteamViewer(name, enabled: true)
            self.startSteam(name)
        })
    }

    /// 켜져 있는 Steam에 `steam://` 주소를 넘긴다 (꺼져 있으면 그 주소로 켜진다)
    func openSteamURL(_ bottle: String, _ url: String) {
        do {
            _ = try GameLaunch.start(steamClient(bottle).openURLProfile(url, among: games), paths: paths, runner: runner, options: .init(detach: true))
        } catch {
            report(error)
        }
    }

    /// 켜져 있는 Steam에 정상 종료(`steam.exe -shutdown`)를 요청한다
    func stopSteam(_ bottle: String) {
        do {
            _ = try GameLaunch.start(steamClient(bottle).shutdownProfile(among: games), paths: paths, runner: runner, options: .init(detach: true))
        } catch {
            report(error)
        }
    }

    /// 이 보틀에서 Steam 말고 돌고 있는 게임이 있나 (Steam을 다시 켜면 게임이 Steam과 끊긴다)
    func isSteamGameRunning(_ bottle: String) -> Bool {
        running.keys.contains { id in
            guard let game = game(id), game.bottle == bottle else { return false }
            return !SteamClient.isSteamExe(game.exe)
        }
    }

    /// 보틀마다 설치된 클라이언트 (STOVE 등). 바탕화면 아이콘이 된다
    var installedClients: [InstalledClient] {
        bottles.flatMap { bottle in
            ClientApp.known.filter { $0.isInstalled(in: bottle.name, paths: paths) }.map { InstalledClient(client: $0, bottle: bottle.name) }
        }
        .map { entry in
            var entry = entry
            // 같은 클라이언트가 여러 보틀에 있으면 보틀 이름을 붙인다
            if bottles.filter({ entry.client.isInstalled(in: $0.name, paths: paths) }).count > 1 { entry.showBottle = true }
            return entry
        }
    }

    /// 클라이언트를 Windows 화면 안에 보이게 켠다. 이미 켜져 있으면 클라이언트가 스스로 창을 다시 띄운다
    func openClient(_ client: ClientApp, bottle: String) {
        let env = ClientCapture.environment(for: client, paths: paths)
        do {
            _ = try GameLaunch.start(client.profile(bottle: bottle), paths: paths, runner: runner,
                                     options: .init(extraEnv: env, detach: true))
        } catch {
            report(error)
        }
    }

    /// Steam 프로필로 Steam을 켠다 (등록된 프로필이면 실행 중으로 보인다)
    func startSteam(_ bottle: String) {
        let profile = steamProfile(bottle)
        do {
            let launch = try GameLaunch.start(profile, paths: paths, runner: runner, options: .init(detach: true))
            if game(profile.id) != nil, running[profile.id] == nil { track(profile, launch) }
        } catch {
            report(error)
        }
    }

    /// 켜져 있는 Steam에 정상 종료(`steam.exe -shutdown`)를 요청하고, 꺼지면 지금 프로필로 다시 켠다
    func restartSteam(_ bottle: String) {
        guard !steamRestarting.contains(bottle) else { return }
        let client = steamClient(bottle)
        do {
            _ = try GameLaunch.start(client.shutdownProfile(among: games), paths: paths, runner: runner, options: .init(detach: true))
        } catch {
            report(error)
            return
        }
        steamRestarting.insert(bottle)
        Task.detached {
            let stopped = client.waitUntilStopped(timeout: 90)
            await self.steamStopped(bottle, stopped: stopped)
        }
    }

    private func steamStopped(_ bottle: String, stopped: Bool) {
        steamRestarting.remove(bottle)
        guard stopped else {
            errorMessage = "Steam이 90초 안에 꺼지지 않았습니다. Steam 창을 닫거나 보틀의 '모두 종료'로 끈 뒤 다시 켜세요"
            return
        }
        startSteam(bottle)
    }
}

struct InstalledClient: Identifiable {
    let client: ClientApp
    let bottle: String
    var showBottle = false
    var id: String { "\(client.id)@\(bottle)" }
    var title: String { showBottle ? "\(client.name) (\(bottle))" : client.name }
}
