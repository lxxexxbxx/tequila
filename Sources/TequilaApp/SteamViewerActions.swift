import Foundation
import SwiftUI
import TequilaKit

/// Steam 창 보기 (`SteamViewer`): 보틀 안 Steam을 원격 디버깅을 켠 채로 켜고 다시 켠다
extension Library {
    /// Steam 창 보기 창을 연다. `bottle`이 nil이면 Steam이 있는 첫 보틀
    func openSteamViewer(_ bottle: String?, openWindow: OpenWindowAction) {
        steamViewerBottle = bottle ?? steamViewerBottle ?? steamBottles.first
        openWindow(id: SteamViewerView.windowID)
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

    /// 이 보틀에서 Steam 말고 돌고 있는 게임이 있나 (Steam을 다시 켜면 게임이 Steam과 끊긴다)
    func isSteamGameRunning(_ bottle: String) -> Bool {
        running.keys.contains { id in
            guard let game = game(id), game.bottle == bottle else { return false }
            return !SteamClient.isSteamExe(game.exe)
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
