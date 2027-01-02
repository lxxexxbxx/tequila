import Foundation

/// 데이터 폴더의 recipes/. 앱이 켜질 때 번들의 것과 똑같이 맞추고, 앱과 CLI는 이 폴더만 읽음
public struct RecipeStore: Sendable {
    public struct Problem: Equatable, Sendable {
        public var file: String
        public var reason: String
    }

    let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    /// 읽은 레시피(id 순)와 건너뛴 파일
    public func load() -> (recipes: [Recipe], problems: [Problem]) {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: paths.recipesDir.path)) ?? [])
            .filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }.sorted()
        var recipes: [Recipe] = []
        var problems: [Problem] = []
        for name in names {
            do {
                let recipe = try Recipe.parse(Data(contentsOf: paths.recipesDir.appendingPathComponent(name)))
                guard recipe.id + ".json" == name else {
                    throw TequilaError.environment(L("파일 이름과 id가 다릅니다: \(recipe.id)"))
                }
                recipes.append(recipe)
            } catch {
                problems.append(Problem(file: name, reason: error.localizedDescription))
            }
        }
        return (recipes, problems)
    }

    public func recipe(_ id: String) -> Recipe? {
        load().recipes.first { $0.id == id }
    }

    /// 번들의 레시피와 데이터 폴더를 똑같이 맞춤 (번들에서 빠진 것은 지움). 바꾼 것이 있으면 true
    @discardableResult
    public static func install(from bundled: URL, paths: Paths) throws -> Bool {
        let fm = FileManager.default
        let names = try fm.contentsOfDirectory(atPath: bundled.path).filter { $0.hasSuffix(".json") }
        // 빈 번들은 빌드가 잘못된 것임. 쓰던 레시피를 지우지 않음
        guard !names.isEmpty else { throw TequilaError.environment(L("앱 안에 레시피가 없습니다: \(bundled.path)")) }
        try fm.createDirectory(at: paths.recipesDir, withIntermediateDirectories: true)
        var changed = false
        for name in names {
            let data = try Data(contentsOf: bundled.appendingPathComponent(name))
            let target = paths.recipesDir.appendingPathComponent(name)
            if let existing = try? Data(contentsOf: target), existing == data { continue }
            try data.write(to: target, options: .atomic)
            changed = true
        }
        for name in try fm.contentsOfDirectory(atPath: paths.recipesDir.path) where !names.contains(name) {
            try fm.removeItem(at: paths.recipesDir.appendingPathComponent(name))
            changed = true
        }
        return changed
    }
}
