import Foundation
import TequilaKit

/// 준비를 물을 때 보일 것과, 끝난 뒤 이어서 할 일
struct PrepareRequest {
    enum Next {
        /// 게임을 켬
        case play
        /// Steam이나 클라이언트 열기
        case open(@MainActor () -> Void)
        case nothing
    }

    let game: GameProfile
    let recipe: Recipe
    let check: RecipeCheck
    /// 같은 보틀의 다른 게임, 껐다 켤 프로그램
    let impact: [String]
    let next: Next
}

enum RecipeSheet: Identifiable {
    case prepare(PrepareRequest)
    case installClient(ClientApp)

    var id: String {
        switch self {
        case .prepare(let request): "prepare-\(request.game.id)"
        case .installClient(let client): "install-\(client.id)"
        }
    }
}

/// 바탕화면 오른쪽 아래 알림
struct DesktopNotice: Identifiable {
    let id = UUID()
    var title: String
    var text: String
    /// 준비할 것이 있는 게임. 버튼이 보이고 저절로 사라지지 않음
    var prepare: String?
    /// 받는 페이지. 버튼이 보이고 저절로 사라지지 않음
    var link: URL?
}

/// 설치 파일이 확인한 것과 다를 때의 질문. 설치하는 스레드가 답을 기다림
final class FileQuestion: Identifiable, @unchecked Sendable {
    let text: String
    private let answered = DispatchSemaphore(value: 0)
    private var accepted = false

    init(text: String) { self.text = text }

    func wait() -> Bool {
        answered.wait()
        return accepted
    }

    func answer(_ accept: Bool) {
        accepted = accept
        answered.signal()
    }
}

/// 백그라운드 작업이 껐던 프로그램을 작업이 끝난 뒤 넘겨받음
private final class StoppedBox: @unchecked Sendable {
    var value = BottleActivity.Stopped()
}

extension Library {
    // MARK: 찾기

    /// 바탕화면과 시작 메뉴에 보일 게임: Steam 자신과, Steam·STOVE에서 지운 게임은 뺌 (설정은 남아 있음)
    var desktopGames: [GameProfile] {
        games.filter { !SteamClient.isSteamExe($0.exe) && !uninstalledGames.contains($0.id) }
    }

    /// 새로 받은 게임을 찾아 등록함. 파일은 뒤에서 보고, 고칠 것이 있을 때만 앞에서 고침
    func scanRecipes() async {
        guard !scanningRecipes else { return }
        scanningRecipes = true
        defer { scanningRecipes = false }
        let paths = paths, games = games
        let found = await Task.detached { () -> (work: Bool, gone: Set<String>, offers: [String: String], failure: String?) in
            let sync = RecipeSync(paths: paths)
            let linked = (try? RecipeStateStore(paths: paths).load())?.games ?? [:]
            let gone = games.filter { linked[$0.id] != nil && !RecipeScanner.isInstalled($0, paths: paths) }.map(\.id)
            let offers = games.reduce(into: [String: String]()) { $0[$1.id] = sync.offer(for: $1)?.id }
            do {
                return (try sync.hasWork(), Set(gone), offers, nil)
            } catch {
                return (false, Set(gone), offers, error.localizedDescription)
            }
        }.value
        if uninstalledGames != found.gone { uninstalledGames = found.gone }
        if recipeOffers != found.offers { recipeOffers = found.offers }
        // 같은 문제를 30초마다 알리지 않음
        if let failure = found.failure, failure != recipeFailure { errorMessage = L("설치된 게임을 확인하지 못했습니다: \(failure)") }
        recipeFailure = found.failure
        guard found.work else { return }
        do {
            let result = try RecipeSync(paths: paths).run()
            syncSetup()
            reload()
            for game in result.added { announce(game) }
        } catch {
            report(error)
        }
    }

    private func announce(_ game: GameProfile) {
        guard let (recipe, check) = try? RecipeNeeds(paths: paths).check(game) else { return }
        let warning = recipe.notices.first { $0.kind == .steamPlayFails }?.text
        let missing = check.missing.isEmpty ? nil : L("켜기 전에 준비할 것이 있습니다: \(check.missing.map(\.title).joined(separator: ", "))")
        notify(DesktopNotice(title: game.displayTitle, text: ([L("바탕화면에 추가했습니다.")] + [warning, missing].compactMap { $0 }).joined(separator: "\n"),
                             prepare: check.missing.isEmpty ? nil : game.id))
    }

    func notify(_ notice: DesktopNotice) {
        notices.append(notice)
        guard notice.prepare == nil, notice.link == nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(12))
            dismissNotice(notice.id)
        }
    }

    func dismissNotice(_ id: UUID) { notices.removeAll { $0.id == id } }

    // MARK: 켜기 전 확인

    private func busyError(_ bottle: String) -> TequilaError {
        .user(L("\(bottle) 보틀에서 다른 작업을 하고 있습니다. 끝난 뒤 다시 눌러 주세요"))
    }

    /// 앱이 켠 게임 중 이 보틀에서 돌고 있는 것
    private func playingTitles(in bottle: String) -> [String] {
        games(in: bottle).filter { running[$0.id] != nil && !SteamClient.isSteamExe($0.exe) }.map(\.displayTitle)
    }

    private nonisolated static func refuse(_ playing: [String]) throws {
        guard playing.isEmpty else {
            throw TequilaError.user(L("게임이 돌고 있습니다 (\(playing.joined(separator: ", "))). 게임을 끈 뒤 다시 눌러 주세요"))
        }
    }

    /// 물을 것이 있으면 창을 띄우고 false
    func recipeAllowsPlaying(_ game: GameProfile) throws -> Bool {
        guard !isBusy(game.bottle) else { throw busyError(game.bottle) }
        let needs = RecipeNeeds(paths: paths)
        guard let (recipe, check) = try needs.check(game) else { return true }
        if let minimum = check.unsupportedMacOS {
            throw TequilaError.user(L("이 레시피에는 macOS \(minimum) 이상이 필요합니다. 게임 상세 화면에서 레시피를 끄면 지금 설정으로 켤 수 있습니다"))
        }
        guard !check.missing.isEmpty || check.differentDXVK != nil else { return true }
        ask(PrepareRequest(game: game, recipe: recipe, check: check, impact: needs.impact(of: check, on: game), next: .play))
        return false
    }

    /// Steam이나 클라이언트를 열기 전에, 그 보틀의 게임에 빠진 것이 있으면 먼저 물음:
    /// 그 안의 버튼으로 켜면 Tequila를 거치지 않음 "나중에"는 앱을 다시 켤 때까지 기억함
    func checkingRecipes(in bottle: String, then open: @escaping @MainActor () -> Void) {
        // 준비나 설치 도중에 프로그램이 켜지면 그 일이 끝나지 않거나 도로 꺼짐
        guard !isBusy(bottle) else { return report(busyError(bottle)) }
        let needs = RecipeNeeds(paths: paths)
        for game in games(in: bottle) where !postponedGames.contains(game.id) && !uninstalledGames.contains(game.id) {
            guard let (recipe, check) = try? needs.check(game), check.unsupportedMacOS == nil, !check.missing.isEmpty else { continue }
            ask(PrepareRequest(game: game, recipe: recipe, check: check, impact: needs.impact(of: check, on: game),
                               next: .open { self.checkingRecipes(in: bottle, then: open) }))
            return
        }
        open()
    }

    /// 알림이나 상세 화면의 "준비하기"
    func askToPrepare(_ id: String) {
        guard let game = game(id) else { return }
        do {
            let needs = RecipeNeeds(paths: paths)
            guard let (recipe, check) = try needs.check(game), !check.missing.isEmpty || check.differentDXVK != nil else {
                notify(DesktopNotice(title: game.displayTitle, text: L("필요한 것이 다 있습니다")))
                return
            }
            ask(PrepareRequest(game: game, recipe: recipe, check: check, impact: needs.impact(of: check, on: game), next: .nothing))
        } catch {
            report(error)
        }
    }

    /// 상세 화면의 "바꾸기": 전에 "이대로 켜기"를 골랐어도 다시 물음
    func askToSwitchDXVK(_ id: String) {
        guard let game = game(id), let bottle = bottle(game.bottle), let entry = recipeState.games[id], let recipe = recipe(entry.recipe) else { return }
        let needs = RecipeNeeds(paths: paths)
        var check = needs.check(recipe, bottle: bottle, accepted: nil)
        check.missing = []
        guard check.differentDXVK != nil else { return }
        ask(PrepareRequest(game: game, recipe: recipe, check: check, impact: needs.impact(of: check, on: game), next: .nothing))
    }

    private func ask(_ request: PrepareRequest) {
        // 앞서 끝난 작업의 결과가 이 창에 보이지 않게
        if busy[request.game.bottle]?.finished == true { dismissTask(request.game.bottle) }
        recipeSheet = .prepare(request)
    }

    // MARK: 준비하기

    /// "준비하기" 또는 (빠진 것이 없으면) "바꾸기"
    func prepare(_ request: PrepareRequest) {
        let game = request.game, paths = paths, runner = runner
        guard !isBusy(game.bottle) else { return }
        dismissTask(game.bottle)
        preparing = game.id
        let stopped = StoppedBox(), playing = playingTitles(in: game.bottle)
        runBottleTask(game.bottle, title: L("\(game.displayTitle) 준비 중"), work: { r in
            try Self.refuse(playing)
            let preparer = RecipePreparer(paths: paths, runner: runner)
            if request.check.missing.isEmpty, let dxvk = request.check.differentDXVK {
                stopped.value = try preparer.switchDXVK(bottle: game.bottle, to: dxvk.verified, log: r.log, renderer: r.renderer)
            } else {
                stopped.value = try preparer.prepare(request.recipe, bottle: game.bottle, log: r.log, renderer: r.renderer) { received, total in
                    r.progress(message: nil, fraction: total > 0 ? Double(received) / Double(total) : nil)
                }
            }
        }, completion: { ok in
            // 실패하면 창에 이유와 "다시 시도"가 남음
            guard ok else { return }
            self.preparing = nil
            self.notices.removeAll { $0.prepare == game.id }
            self.closeSheet(of: game.id)
            self.reopen(stopped.value, after: request)
            self.proceed(request)
        })
    }

    /// "나중에": 아무것도 바꾸지 않음. 게임은 켜지 않고, Steam이나 클라이언트는 그대로 열기
    func postpone(_ request: PrepareRequest) {
        closeSheet(of: request.game.id)
        preparing = nil
        if busy[request.game.bottle]?.finished == true { dismissTask(request.game.bottle) }
        if case .open = request.next {
            postponedGames.insert(request.game.id)
            proceed(request)
        }
    }

    /// "이대로 켜기": 지금 DXVK 버전을 기억하고 다시 묻지 않음
    func acceptDXVK(_ request: PrepareRequest) {
        guard let current = request.check.differentDXVK?.current else { return }
        do {
            try RecipeStateStore(paths: paths).update { $0.accepted[request.game.id] = current }
            reload()
        } catch {
            return report(error)
        }
        closeSheet(of: request.game.id)
        proceed(request)
    }

    private func closeSheet(of game: String) {
        if case .prepare(let shown) = recipeSheet, shown.game.id == game { recipeSheet = nil }
    }

    private func proceed(_ request: PrepareRequest) {
        switch request.next {
        case .play: play(request.game)
        case .open(let open): open()
        case .nothing: break
        }
    }

    /// 준비하느라 끈 Steam과 클라이언트를 다시 켬. 이어서 할 일이 스스로 켜는 것은 뺌
    private func reopen(_ stopped: BottleActivity.Stopped, after request: PrepareRequest) {
        var opened: GameProfile?
        var waitsForSteam = false
        switch request.next {
        case .open: return
        case .play:
            let target = try? LaunchTarget.resolve(request.game, among: games, paths: paths, runner: runner)
            opened = target?.profile
            waitsForSteam = target?.waitsForSteam ?? false
        case .nothing: break
        }
        if stopped.steam, !waitsForSteam { startSteam(request.game.bottle) }
        for client in stopped.clients where client.exe != opened?.exe { openClient(client, bottle: request.game.bottle) }
    }

    // MARK: 켜고 끄기 (상세 화면)

    func recipe(_ id: String) -> Recipe? { recipes.first { $0.id == id } }

    func setRecipe(_ id: String, enabled: Bool) {
        do {
            let sync = RecipeSync(paths: paths)
            if enabled { try sync.enable(id) } else { try sync.disable(id) }
            syncSetup()
            reload()
            recipeOffers[id] = nil
        } catch {
            report(error)
        }
    }

    // MARK: 클라이언트 설치

    /// 아직 없는, 여기서 설치할 수 있는 클라이언트 (시작 메뉴와 추가 메뉴의 "STOVE 설치…")
    var installableClients: [ClientApp] {
        ClientApp.known.filter { client in
            guard let installer = clientInstaller(client) else { return false }
            // 설치가 WebView2 앞에서 멈췄으면 이어서 할 수 있게 남겨 둠
            if client.isInstalled(in: installer.bottle, paths: paths) { return !installer.isFinished }
            return !bottles.contains { client.isInstalled(in: $0.name, paths: paths) }
        }
    }

    func clientInstaller(_ client: ClientApp) -> ClientInstaller? { try? ClientInstaller(client: client, paths: paths, runner: runner) }

    func askToInstall(_ client: ClientApp) {
        guard !runtimes.isEmpty else {
            errorMessage = L("Wine 런타임이 없습니다. 처음 설정을 먼저 하세요")
            sheet = .firstRun
            return
        }
        guard let installer = clientInstaller(client) else { return }
        if let minimum = installer.minimumMacOS {
            errorMessage = L("\(client.name) 설치에는 macOS \(minimum) 이상이 필요합니다")
            return
        }
        if busy[installer.bottle]?.finished == true { dismissTask(installer.bottle) }
        recipeSheet = .installClient(client)
    }

    func install(_ client: ClientApp) {
        guard let installer = clientInstaller(client), !isBusy(installer.bottle) else { return }
        dismissTask(installer.bottle)
        let playing = playingTitles(in: installer.bottle)
        runBottleTask(installer.bottle, title: L("\(client.name) 설치 중"), work: { r in
            try Self.refuse(playing)
            try installer.install(
                acceptDifferentFile: { file in
                    let question = FileQuestion(text: file)
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            self.fileQuestion = question
                            // 창을 숨겼어도 답을 받아야 이어 감
                            self.recipeSheet = .installClient(client)
                        }
                    }
                    return question.wait()
                },
                log: r.log, renderer: r.renderer
            ) { received, total in
                r.progress(message: nil, fraction: total > 0 ? Double(received) / Double(total) : nil)
            }
        }, completion: { ok in
            guard ok else { return }
            if case .installClient(let shown) = self.recipeSheet, shown.id == client.id { self.recipeSheet = nil }
            self.openClient(client, bottle: installer.bottle)
            self.notify(DesktopNotice(title: client.name, text: L("설치했습니다. 창이 뜨면 로그인하세요.")))
        })
    }

    func answerFileQuestion(_ accept: Bool) {
        fileQuestion?.answer(accept)
        fileQuestion = nil
    }
}
