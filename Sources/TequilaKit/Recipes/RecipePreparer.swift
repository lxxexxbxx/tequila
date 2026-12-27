import Foundation

/// 레시피에 빠진 것을 받아 보틀에 넣는다. 끝난 단계는 남기므로, 실패한 뒤 다시 부르면 빠진 것부터 이어 간다
public struct RecipePreparer: Sendable {
    let paths: Paths
    let runner: any ProcessRunner

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    /// 보틀을 꺼야 하는 것이 있으면 먼저 끈다. 게임이 돌고 있으면 아무것도 하지 않고 던진다.
    /// 껐던 프로그램을 돌려준다
    @discardableResult
    public func prepare(
        _ recipe: Recipe, bottle: String,
        log: @escaping @Sendable (String) -> Void = { _ in },
        renderer: @escaping @Sendable (RendererEvent) -> Void = { _ in },
        progress: @escaping @Sendable (_ received: Int64, _ total: Int64) -> Void = { _, _ in }
    ) throws -> BottleActivity.Stopped {
        let store = BottleStore(paths: paths)
        let check = RecipeNeeds(paths: paths).check(recipe, bottle: try store.load(bottle), accepted: nil)
        guard !check.missing.isEmpty else { return .init() }
        var stopped = BottleActivity.Stopped()
        if check.restartsBottle {
            try requireIdle(bottle)
            // 받기를 먼저 끝낸다: 받다가 실패하면 쓰던 Steam이나 STOVE를 끄지 않는다
            let kinds = check.missing.map(\.kind)
            if kinds.contains(.dxvk) { _ = try RendererManager(paths: paths, runner: runner).ensureDXVK(version: recipe.needs.dxvk, events: renderer) }
            if kinds.contains(.mesa) { _ = try MesaManager(paths: paths, runner: runner).ensure(events: renderer) }
            stopped = try stopIfIdle(bottle, log: log)
        }

        for need in check.missing {
            log(need.title)
            switch need.kind {
            case .kosmicKrisp:
                _ = try KosmicKrispManager(paths: paths, runner: runner).ensure(events: renderer)
            case .locale:
                var config = try store.load(bottle)
                config.locale = recipe.needs.locale
                try store.save(config)
            case .dll:
                var config = try store.load(bottle)
                let mine = DllOverrides.merge([config.dllOverrides])
                for (name, mode) in DllOverrides.merge([recipe.needs.dllOverrides]) where mine[name] == nil { config.dllOverrides[name] = mode }
                try store.save(config)
            case .dxvk:
                try RendererManager(paths: paths, runner: runner).switchRenderer(bottle: bottle, to: .dxvk, dxvkVersion: recipe.needs.dxvk, events: renderer)
            case .mesa:
                try MesaManager(paths: paths, runner: runner).enable(bottle: bottle, events: renderer)
            case .webView2:
                try WebView2Installer(paths: paths, runner: runner).install(bottle: bottle, progress: progress)
            }
        }
        return stopped
    }

    /// 확인한 DXVK 판으로 바꾼다. 껐던 프로그램을 돌려준다
    @discardableResult
    public func switchDXVK(
        bottle: String, to version: String, log: @escaping @Sendable (String) -> Void = { _ in },
        renderer: @escaping @Sendable (RendererEvent) -> Void = { _ in }
    ) throws -> BottleActivity.Stopped {
        try requireIdle(bottle)
        let manager = RendererManager(paths: paths, runner: runner)
        _ = try manager.ensureDXVK(version: version, events: renderer)
        let stopped = try stopIfIdle(bottle, log: log)
        try manager.switchRenderer(bottle: bottle, to: .dxvk, dxvkVersion: version, events: renderer)
        return stopped
    }

    private func requireIdle(_ bottle: String) throws {
        let games = try BottleActivity(paths: paths, runner: runner).games(in: bottle)
        guard games.isEmpty else {
            throw TequilaError.user("게임이 돌고 있습니다 (\(games.joined(separator: ", "))). 게임을 끈 뒤 다시 눌러 주세요")
        }
    }

    private func stopIfIdle(_ bottle: String, log: @Sendable (String) -> Void) throws -> BottleActivity.Stopped {
        try requireIdle(bottle)
        log("\(bottle) 보틀의 프로그램을 끄는 중")
        return try BottleActivity(paths: paths, runner: runner).stop(bottle)
    }
}
