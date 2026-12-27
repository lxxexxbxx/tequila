import Foundation

/// recipe-state.json — 게임마다 어떤 레시피를 쓰는지. games.json과 따로 둔다: 레시피를 모르는 옛 버전이
/// games.json을 다시 쓰면 모르는 항목이 사라진다. 레시피의 값은 여기에도 쓰지 않는다 (켤 때 합친다)
public struct RecipeState: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var recipe: String
        public var enabled: Bool
        /// 끈 뒤에도 이 방법으로 켠다
        public var launch: LaunchMethod

        public init(recipe: String, enabled: Bool, launch: LaunchMethod) {
            self.recipe = recipe
            self.enabled = enabled
            self.launch = launch
        }
    }

    /// 사용자가 등록을 해제한 게임. 자동으로 다시 넣지 않는다
    public struct Dismissal: Codable, Hashable, Sendable {
        public var recipe: String
        public var bottle: String

        public init(recipe: String, bottle: String) {
            self.recipe = recipe
            self.bottle = bottle
        }
    }

    /// 게임 id → 레시피
    public var games: [String: Entry] = [:]
    public var dismissed: [Dismissal] = []
    /// 게임 id → 확인한 판과 다르지만 그대로 쓰기로 한 DXVK 판
    public var accepted: [String: String] = [:]

    public init() {}

    enum CodingKeys: String, CodingKey { case games, dismissed, accepted }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        games = try c.decodeIfPresent([String: Entry].self, forKey: .games) ?? [:]
        dismissed = try c.decodeIfPresent([Dismissal].self, forKey: .dismissed) ?? []
        accepted = try c.decodeIfPresent([String: String].self, forKey: .accepted) ?? [:]
    }
}

public struct RecipeStateStore: Sendable {
    let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    public func load() throws -> RecipeState {
        guard FileOps.exists(paths.recipeStateFile) else { return RecipeState() }
        return try JSONFile.read(RecipeState.self, from: paths.recipeStateFile)
    }

    /// 읽을 수 없는 파일은 덮어쓰지 않고 던진다. 바뀐 것이 없으면 쓰지 않는다
    public func update(_ change: (inout RecipeState) -> Void) throws {
        let old = try load()
        var new = old
        change(&new)
        if new != old { try JSONFile.write(new, to: paths.recipeStateFile) }
    }
}
