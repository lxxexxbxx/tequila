import Foundation
import Testing
@testable import TequilaKit

/// 저장소의 support/recipes
enum BundledRecipes {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("support/recipes", isDirectory: true)

    static func install(into home: TempHome) throws {
        _ = try RecipeStore.install(from: directory, paths: home.paths)
    }
}

@Suite("레시피 파일")
struct RecipeTests {
    static func minimal(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> Data {
        var json: [String: Any] = [
            "schema": 1, "id": "sample", "title": "Sample",
            "match": ["steamAppId": 10, "exe": "Game.exe"], "launch": "exe",
        ]
        change(&json)
        return try JSONSerialization.data(withJSONObject: json)
    }

    @Test func bundledRecipesParse() throws {
        let files = try FileManager.default.contentsOfDirectory(at: BundledRecipes.directory, includingPropertiesForKeys: nil)
        #expect(files.count == 3)
        for file in files {
            let recipe = try Recipe.parse(Data(contentsOf: file))
            #expect(recipe.id + ".json" == file.lastPathComponent)
            #expect(!recipe.verified.isEmpty)
            #expect(recipe.needs.minimumMacOS == 26)
        }
        let elden = try Recipe.parse(Data(contentsOf: BundledRecipes.directory.appendingPathComponent("eldenring.json")))
        #expect(elden.vulkanDriver == .relay)
        #expect(elden.launchMethod == .exe)
        let ron = try Recipe.parse(Data(contentsOf: BundledRecipes.directory.appendingPathComponent("ready-or-not.json")))
        #expect(ron.launchMethod == .steam(1144200))
        let chaos = try Recipe.parse(Data(contentsOf: BundledRecipes.directory.appendingPathComponent("chaos-zero-nightmare.json")))
        #expect(chaos.launchMethod == .client("stove"))
    }

    @Test func rejectsWhatItCannotTrust() throws {
        #expect(throws: Never.self) { try Recipe.parse(Self.minimal()) }
        let bad: [(inout [String: Any]) -> Void] = [
            { $0["schema"] = 2 },
            { $0["envv"] = ["A": "1"] },
            { $0["needs"] = ["mesaa": "1"] },
            { $0["id"] = "../x" },
            { $0["env"] = ["VK_DRIVER_FILES": "/Users/someone/icd.json"] },
            { $0["env"] = ["X": "~/x"] },
            { $0["env"] = ["WINEPREFIX": "x"] },
            { $0["dllOverrides"] = ["d3d11": "zzz"] },
            { $0["launch"] = "steam"; $0["env"] = ["A": "1"] },
            { $0["launch"] = "steam"; $0["vulkanDriver"] = "kosmickrisp" },
            { $0["launch"] = "steam"; $0["match"] = ["client": "stove", "exe": "C:\\a.exe"] },
            { $0["launch"] = "client" },
            { $0["match"] = ["client": "unknown", "exe": "C:\\a.exe"] },
            { $0["match"] = ["exe": "a.exe"] },
            { $0["match"] = ["steamAppId": 10, "exe": "../../a.exe"] },
        ]
        for (index, change) in bad.enumerated() {
            #expect(throws: TequilaError.self, "\(index)") { try Recipe.parse(Self.minimal(change)) }
        }
    }

    @Test func badFileIsSkippedAndNamed() throws {
        let home = try TempHome()
        try BundledRecipes.install(into: home)
        try makeTree(home.paths.recipesDir, ["broken.json": "{", "future.json": #"{"schema": 9}"#, "notes.txt": "x"])
        let (recipes, problems) = RecipeStore(paths: home.paths).load()
        #expect(recipes.map(\.id).sorted() == ["chaos-zero-nightmare", "eldenring", "ready-or-not"])
        #expect(problems.map(\.file) == ["broken.json", "future.json"])
    }

    @Test func noFolderMeansNoRecipes() throws {
        let (recipes, problems) = RecipeStore(paths: try TempHome().paths).load()
        #expect(recipes.isEmpty && problems.isEmpty)
    }

    @Test func installMirrorsTheBundle() throws {
        let home = try TempHome()
        let bundle = home.url.appendingPathComponent("bundle")
        try makeTree(bundle, ["a.json": "1", "b.json": "2"])
        #expect(try RecipeStore.install(from: bundle, paths: home.paths))
        #expect(try !RecipeStore.install(from: bundle, paths: home.paths))
        try FileManager.default.removeItem(at: bundle.appendingPathComponent("b.json"))
        try Data("9".utf8).write(to: home.paths.recipesDir.appendingPathComponent("a.json"))
        #expect(try RecipeStore.install(from: bundle, paths: home.paths))
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.paths.recipesDir.path) == ["a.json"])
        #expect(try String(contentsOf: home.paths.recipesDir.appendingPathComponent("a.json"), encoding: .utf8) == "1")
    }

    @Test func verifiedNeedsChipAndMajorVersion() throws {
        let recipe = try Recipe.parse(Self.minimal { $0["verified"] = [["chip": "M6", "macOS": "27.3", "date": "2026-12-27"]] })
        #expect(recipe.isVerified(chip: "M6", macOSMajor: 27))
        #expect(!recipe.isVerified(chip: "M3", macOSMajor: 27))
        #expect(!recipe.isVerified(chip: "M6 Pro", macOSMajor: 27))
        #expect(!recipe.isVerified(chip: "M6", macOSMajor: 26))
        #expect(MacInfo.chip(fromBrand: "Apple M6 Pro") == "M6 Pro")
    }

    @Test func launchMethodText() throws {
        for (method, text) in [(LaunchMethod.exe, "exe"), (.steam(1144200), "steam:1144200"), (.client("stove"), "client:stove")] {
            #expect(try JSONEncoder().encode([method]) == Data("[\"\(text)\"]".utf8))
            #expect(try JSONDecoder().decode([LaunchMethod].self, from: Data("[\"\(text)\"]".utf8)) == [method])
        }
        #expect(throws: (any Error).self) { try JSONDecoder().decode([LaunchMethod].self, from: Data(#"["steam:x"]"#.utf8)) }
    }
}
