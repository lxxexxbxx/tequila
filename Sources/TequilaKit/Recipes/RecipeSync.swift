import Foundation

/// 설치된 게임을 등록하고 레시피와 잇는다. 여러 번 돌려도 같은 결과다
///
/// 이미 등록된 게임의 켜는 방법은 바꾸지 않고, 직접 넣은 값 중 레시피와 다른 것은 지우지 않는다
public struct RecipeSync: Sendable {
    public struct Result: Equatable, Sendable {
        /// 새로 등록한 게임
        public var added: [GameProfile] = []
        /// 등록돼 있던 게임 중 레시피를 켠 것의 id
        public var linked: [String] = []

        public init() {}
    }

    let paths: Paths
    let macOSMajor: Int

    public init(paths: Paths, macOSMajor: Int = MacInfo.macOSMajor) {
        self.paths = paths
        self.macOSMajor = macOSMajor
    }

    /// 이 macOS에서 쓸 수 있는 레시피
    private func usableRecipes() -> [Recipe] {
        RecipeStore(paths: paths).load().recipes.filter { ($0.needs.minimumMacOS ?? 0) <= macOSMajor }
    }

    /// 할 일: 레시피를 켤 등록된 게임과, 새로 등록할 게임. 아무것도 쓰지 않는다
    private func plan() throws -> (link: [(GameProfile, Recipe)], add: [InstalledRecipeGame]) {
        let recipes = usableRecipes()
        guard !recipes.isEmpty else { return ([], []) }
        // 둘 중 하나라도 읽을 수 없으면 아무것도 하지 않는다
        let profiles = try GameStore(paths: paths).all()
        let state = try RecipeStateStore(paths: paths).load()
        let scanner = RecipeScanner(paths: paths)

        let link = profiles.compactMap { profile -> (GameProfile, Recipe)? in
            guard state.games[profile.id] == nil, profile.launcher == .wine,
                  let recipe = scanner.recipe(for: profile, in: recipes), canLink(profile, to: recipe) else { return nil }
            return (profile, recipe)
        }
        let add = scanner.installed(recipes).filter { found in
            let key = scanner.key(found.exe, bottle: found.bottle)
            return !state.dismissed.contains(.init(recipe: found.recipe.id, bottle: found.bottle))
                && !profiles.contains { $0.bottle == found.bottle && scanner.key($0.exe, bottle: $0.bottle) == key }
        }
        return (link, add)
    }

    /// `run`이 고칠 것이 있나. 앱이 뒤에서 자주 확인할 때 쓴다
    public func hasWork() throws -> Bool {
        let plan = try plan()
        return !plan.link.isEmpty || !plan.add.isEmpty
    }

    @discardableResult
    public func run() throws -> Result {
        var result = Result()
        let plan = try plan()
        for (profile, recipe) in plan.link {
            try link(profile, to: recipe)
            result.linked.append(profile.id)
        }
        let games = GameStore(paths: paths)
        var taken = Set(try games.all().map(\.id))
        for found in plan.add {
            let id = Identifier.unique(from: [found.recipe.id], taken: taken)
            let profile = GameProfile(id: id, title: found.recipe.title, bottle: found.bottle, exe: found.exe)
            // 상태를 먼저 쓴다: 중간에 끊겨도 다음에 켜는 방법까지 맞게 다시 등록된다
            try RecipeStateStore(paths: paths).update {
                $0.games[id] = .init(recipe: found.recipe.id, enabled: true, launch: found.recipe.launchMethod)
            }
            try games.add(profile)
            taken.insert(id)
            result.added.append(profile)
        }
        return result
    }

    /// 직접 넣은 값이 레시피와 달라 자동으로 켜지 않은 게임의 레시피 (상세 화면의 "레시피 사용")
    public func offer(for game: GameProfile) -> Recipe? {
        guard game.launcher == .wine, let state = try? RecipeStateStore(paths: paths).load(), state.games[game.id] == nil else { return nil }
        return RecipeScanner(paths: paths).recipe(for: game, in: usableRecipes())
    }

    public func enable(_ gameID: String) throws {
        let game = try GameStore(paths: paths).get(gameID)
        if let entry = try RecipeStateStore(paths: paths).load().games[gameID] {
            guard RecipeStore(paths: paths).recipe(entry.recipe) != nil else { throw RecipeLayer.missing(entry.recipe) }
            try RecipeStateStore(paths: paths).update { $0.games[gameID]?.enabled = true }
            try stripEqualValues([gameID])
        } else if let recipe = offer(for: game) {
            try link(game, to: recipe)
        } else {
            throw TequilaError.user("\(game.displayTitle)에 맞는 레시피가 없습니다 — `tequila recipe list`로 확인하세요")
        }
    }

    public func disable(_ gameID: String) throws {
        _ = try GameStore(paths: paths).get(gameID)
        guard try RecipeStateStore(paths: paths).load().games[gameID] != nil else {
            throw TequilaError.user("이 게임은 레시피를 쓰지 않습니다: \(gameID)")
        }
        try RecipeStateStore(paths: paths).update { $0.games[gameID]?.enabled = false }
    }

    private func link(_ game: GameProfile, to recipe: Recipe) throws {
        try RecipeStateStore(paths: paths).update { $0.games[game.id] = .init(recipe: recipe.id, enabled: true, launch: .exe) }
        try stripEqualValues([game.id])
    }

    // MARK: 직접 넣은 값과 비교

    private func canLink(_ game: GameProfile, to recipe: Recipe) -> Bool {
        let rest = withoutEqualValues(game, recipe: recipe)
        return rest.env.isEmpty && rest.dllOverrides.isEmpty
    }

    /// 레시피를 켠 게임들에서 레시피와 같은 값을 뺀다. 처음 빼기 전에 games.json을 한 번 복사해 둔다
    func stripEqualValues(_ ids: [String]) throws {
        let state = try RecipeStateStore(paths: paths).load()
        let recipes = RecipeStore(paths: paths).load().recipes
        let games = GameStore(paths: paths)
        for id in ids {
            guard let entry = state.games[id], entry.enabled, let recipe = recipes.first(where: { $0.id == entry.recipe }) else { continue }
            let game = try games.get(id)
            let stripped = withoutEqualValues(game, recipe: recipe)
            guard stripped != game else { continue }
            if !FileOps.exists(paths.gamesBackupFile) {
                try FileManager.default.copyItem(at: paths.gamesFile, to: paths.gamesBackupFile)
            }
            try games.update(stripped)
        }
    }

    private func withoutEqualValues(_ game: GameProfile, recipe: Recipe) -> GameProfile {
        var game = game
        let dlls = DllOverrides.merge([recipe.dllOverrides])
        game.env = game.env.filter { !isRecipeValue($0.key, $0.value, recipe: recipe, bottle: game.bottle) }
        game.dllOverrides = game.dllOverrides.filter { name, mode in
            dlls[DllOverrides.normalize(name)] != mode.replacingOccurrences(of: " ", with: "")
        }
        return game
    }

    private func isRecipeValue(_ key: String, _ value: String, recipe: Recipe, bottle: String) -> Bool {
        if recipe.env[key] == value { return true }
        guard let driver = recipe.vulkanDriver, let path = componentPath(value) else { return false }
        // 보틀이 쓰는 판이나 확인한 판의 경로면 레시피가 만들 값과 같다
        let config = try? BottleStore(paths: paths).load(bottle)
        let resolved = config.flatMap { RecipeLayer.kosmicKrispVersion(for: recipe, bottle: $0, paths: paths) }
        let versions = [resolved, recipe.needs.kosmicKrisp].compactMap { $0 }
        // 옮겨 온 설정의 다른 판 경로처럼 여기 없는 파일이면 쓸모가 없으니 레시피에 맡긴다
        let gone = !FileOps.exists(URL(fileURLWithPath: value))
        func isDriver(_ file: String) -> Bool {
            versions.contains { path == "kosmickrisp/\($0)/\(file)" } || gone && path.hasPrefix("kosmickrisp/") && path.hasSuffix("/\(file)")
        }
        switch (driver, key) {
        case (.relay, "VK_DRIVER_FILES"): return path == "vkshim/\(VulkanShim.manifestName)"
        case (.relay, VulkanShim.driverVariable): return isDriver(KosmicKrispComponent.libraryName)
        case (.kosmickrisp, "VK_DRIVER_FILES"): return isDriver(KosmicKrispComponent.icdFileName)
        default: return false
        }
    }

    /// tequila 데이터 폴더(이 맥 것이나, 옮겨 온 설정에 든 다른 맥 것)의 components 아래 경로
    private func componentPath(_ value: String) -> String? {
        for marker in [paths.componentsDir.path + "/", "/Library/Application Support/tequila/components/"] {
            if let range = value.range(of: marker) { return String(value[range.upperBound...]) }
        }
        return nil
    }
}
