import Foundation

/// games.json — 게임 프로필 목록.
public struct GameStore: Sendable {
    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    public func all() throws -> [GameProfile] {
        guard FileOps.exists(paths.gamesFile) else { return [] }
        return try JSONFile.read([GameProfile].self, from: paths.gamesFile)
    }

    public func save(_ games: [GameProfile]) throws {
        try JSONFile.write(games.sorted { $0.id < $1.id }, to: paths.gamesFile)
    }

    public func get(_ id: String) throws -> GameProfile {
        try Identifier.validate(id, kind: "게임")
        guard let game = try all().first(where: { $0.id == id }) else {
            throw BottleError.user("게임 프로필 없음: \(id) — `bottle game list`로 확인하세요")
        }
        return game
    }

    public func add(_ game: GameProfile) throws {
        try Identifier.validate(game.id, kind: "게임")
        var games = try all()
        guard !games.contains(where: { $0.id == game.id }) else {
            throw BottleError.user("이미 있는 게임 id입니다: \(game.id)")
        }
        games.append(game)
        try save(games)
    }

    public func update(_ game: GameProfile) throws {
        var games = try all()
        guard let idx = games.firstIndex(where: { $0.id == game.id }) else {
            throw BottleError.user("게임 프로필 없음: \(game.id)")
        }
        games[idx] = game
        try save(games)
    }

    /// 프로필만 지운다. 게임 파일은 건드리지 않는다.
    public func remove(_ ids: [String]) throws {
        let set = Set(ids)
        let games = try all()
        let missing = set.subtracting(games.map(\.id))
        guard missing.isEmpty else {
            throw BottleError.user("게임 프로필 없음: \(missing.sorted().joined(separator: ", "))")
        }
        try save(games.filter { !set.contains($0.id) })
    }

    public func using(bottle: String) throws -> [GameProfile] {
        try all().filter { $0.bottle == bottle }
    }
}
