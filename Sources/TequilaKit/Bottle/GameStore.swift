import Foundation

/// games.json: 게임 프로필 목록.
public struct GameStore: Sendable {
    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    public func all() throws -> [GameProfile] {
        guard FileOps.exists(paths.gamesFile) else { return [] }
        return try JSONFile.read([GameProfile].self, from: paths.gamesFile)
    }

    /// macOS 경로는 홈 기준(~/...)으로 바꿔 저장함. 사용자명이 다른 기기에서도 그대로 쓰기 위함
    public func save(_ games: [GameProfile]) throws {
        let home = paths.userHome.path
        let normalized = games.map { game -> GameProfile in
            var g = game
            g.exe = HomePath.abbreviate(g.exe, home: home)
            return g
        }
        try JSONFile.write(normalized.sorted { $0.id < $1.id }, to: paths.gamesFile)
    }

    public func get(_ id: String) throws -> GameProfile {
        try Identifier.validate(id, kind: L("게임"))
        guard let game = try all().first(where: { $0.id == id }) else {
            throw TequilaError.user(L("게임 프로필 없음: \(id), `tequila game list`로 확인하세요"))
        }
        return game
    }

    public func add(_ game: GameProfile) throws {
        try Identifier.validate(game.id, kind: L("게임"))
        var games = try all()
        guard !games.contains(where: { $0.id == game.id }) else {
            throw TequilaError.user(L("이미 있는 게임 id입니다: \(game.id)"))
        }
        games.append(game)
        try save(games)
        forgetDismissal(of: game)
    }

    public func update(_ game: GameProfile) throws {
        var games = try all()
        guard let idx = games.firstIndex(where: { $0.id == game.id }) else {
            throw TequilaError.user(L("게임 프로필 없음: \(game.id)"))
        }
        games[idx] = game
        try save(games)
    }

    /// 마지막 실행 시각을 지금으로
    public func markPlayed(_ id: String) throws {
        var game = try get(id)
        game.lastPlayedAt = Date()
        try update(game)
    }

    /// 프로필만 지움. 게임 파일은 건드리지 않음
    public func remove(_ ids: [String]) throws {
        let set = Set(ids)
        let games = try all()
        let missing = set.subtracting(games.map(\.id))
        guard missing.isEmpty else {
            throw TequilaError.user(L("게임 프로필 없음: \(missing.sorted().joined(separator: ", "))"))
        }
        rememberRemoval(of: games.filter { set.contains($0.id) })
        try save(games.filter { !set.contains($0.id) })
    }

    // MARK: 레시피 (recipe-state.json을 읽을 수 없으면 건너뜀. 게임 등록·해제까지 막지 않음)

    /// 사용자가 등록을 해제한 게임은 자동으로 다시 등록하지 않음. 보틀째 지웠으면 기억할 것이 없음
    private func rememberRemoval(of games: [GameProfile]) {
        let recipes = RecipeStore(paths: paths).load().recipes
        let scanner = RecipeScanner(paths: paths), bottles = BottleStore(paths: paths)
        try? RecipeStateStore(paths: paths).update { state in
            for game in games {
                let entry = state.games.removeValue(forKey: game.id)
                state.accepted[game.id] = nil
                guard bottles.exists(game.bottle), let recipe = entry?.recipe ?? scanner.recipe(for: game, in: recipes)?.id else { continue }
                let dismissal = RecipeState.Dismissal(recipe: recipe, bottle: game.bottle)
                if !state.dismissed.contains(dismissal) { state.dismissed.append(dismissal) }
            }
        }
    }

    /// 사용자가 직접 다시 등록했음
    private func forgetDismissal(of game: GameProfile) {
        let store = RecipeStateStore(paths: paths)
        guard let state = try? store.load(), state.dismissed.contains(where: { $0.bottle == game.bottle }),
              let recipe = RecipeScanner(paths: paths).recipe(for: game, in: RecipeStore(paths: paths).load().recipes) else { return }
        try? store.update { $0.dismissed.removeAll { $0 == .init(recipe: recipe.id, bottle: game.bottle) } }
    }

    public func using(bottle: String) throws -> [GameProfile] {
        try all().filter { $0.bottle == bottle }
    }
}
