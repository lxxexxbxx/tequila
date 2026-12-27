import Foundation
import Testing
@testable import TequilaKit

@Suite("게임을 켤 때 실제로 실행할 것")
struct LaunchTargetTests {
    static let ron = GameProfile(id: "ready-or-not", bottle: "jp", exe: RecipeHome.ronExe)

    static func target(_ home: TempHome, _ game: GameProfile, launch: LaunchMethod?, enabled: Bool = true, env: [String: String] = [:]) throws -> LaunchTarget {
        if let launch {
            try RecipeStateStore(paths: home.paths).update { $0.games[game.id] = .init(recipe: "ready-or-not", enabled: enabled, launch: launch) }
        }
        return try LaunchTarget.resolve(game, among: [game], extraEnv: env, paths: home.paths, runner: FakeProcessRunner())
    }

    @Test func gameWithoutARecipeStartsItsExe() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installRoN(home)
        let target = try Self.target(home, Self.ron, launch: nil, env: ["A": "1"])
        #expect(target.profile == Self.ron && target.extraEnv == ["A": "1"] && target.notice == nil)
        #expect(target.waitsForSteam)
        #expect(try !Self.target(home, GameProfile(id: "x", bottle: "jp", exe: #"C:\Games\x.exe"#), launch: nil).waitsForSteam)
    }

    /// 레시피를 꺼도 켜는 방법은 게임 설정이라 남는다
    @Test(arguments: [true, false]) func steamGameIsHandedToSteam(enabled: Bool) throws {
        let home = try RecipeHome.make()
        let target = try Self.target(home, Self.ron, launch: .steam(1144200), enabled: enabled)
        #expect(target.profile.args == ["steam://rungameid/1144200"] && SteamClient.isSteamExe(target.profile.exe))
        #expect(target.waitsForSteam && target.profile.bottle == "jp")
    }

    @Test func clientGameOpensTheClient() throws {
        let home = try RecipeHome.make()
        let target = try Self.target(home, Self.ron, launch: .client("stove"))
        #expect(target.profile == ClientApp.stove.profile(bottle: "jp") && !target.waitsForSteam)
        #expect(target.notice == "STOVE에서 게임 시작을 누르세요")
        #expect(throws: TequilaError.self) { try Self.target(home, Self.ron, launch: .client("nope")) }
    }

    @Test(arguments: [LaunchMethod.steam(1), .client("stove")]) func environmentCannotReachTheGame(launch: LaunchMethod) throws {
        let home = try RecipeHome.make()
        #expect(throws: TequilaError.self) { try Self.target(home, Self.ron, launch: launch, env: ["A": "1"]) }
    }

    @Test func brokenStateStillStartsTheGame() throws {
        let home = try RecipeHome.make()
        try Data("{".utf8).write(to: home.paths.recipeStateFile)
        #expect(try Self.target(home, Self.ron, launch: nil).profile == Self.ron)
        #expect(try RecipeNeeds(paths: home.paths, macOSMajor: 27).check(Self.ron) == nil)
    }

    @Test func impactNamesOtherGamesAndPrograms() throws {
        let home = try RecipeHome.make()
        try RecipeHome.installRoN(home)
        try RecipeSync(paths: home.paths, macOSMajor: 27).run()
        try GameStore(paths: home.paths).add(GameProfile(id: "other", title: "다른 게임", bottle: "jp", exe: #"C:\o.exe"#))
        try Data().write(to: home.paths.prefixDir("jp").appendingPathComponent("drive_c/o.exe"))
        let needs = RecipeNeeds(paths: home.paths, macOSMajor: 27)
        let game = try GameStore(paths: home.paths).get("ready-or-not")
        let check = try #require(try needs.check(game)).check
        #expect(needs.impact(of: check, on: game) == ["jp 보틀의 다른 게임에도 적용됩니다: 다른 게임", "켜져 있으면 껐다 켭니다: Steam"])
        #expect(needs.impact(of: RecipeCheck(), on: game).isEmpty)
    }
}
