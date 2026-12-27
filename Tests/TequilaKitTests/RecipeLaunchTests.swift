import Foundation
import Testing
@testable import TequilaKit

@Suite("레시피를 켤 때 합치기")
struct RecipeLaunchTests {
    /// KosmicKrisp와 중계 드라이버가 있고, 엘든링이 레시피로 등록된 임시 홈
    static func makeHome(env: [String: String] = [:], dll: [String: String] = [:], entry: Bool = true, enabled: Bool = true) throws -> TempHome {
        let home = try KosmicKrispTests.makeHome()
        try BundledRecipes.install(into: home)
        try makeTree(VulkanShim.directory(paths: home.paths), [VulkanShim.manifestName: "{}", VulkanShim.fileName: "x"])
        try makeTree(home.paths.prefixDir("jp"), ["drive_c/Games/Game/eldenring.exe": ""])
        try GameStore(paths: home.paths).add(GameProfile(
            id: "eldenring", bottle: "jp", exe: #"C:\Games\Game\eldenring.exe"#, env: env, dllOverrides: dll
        ))
        if entry {
            try RecipeStateStore(paths: home.paths).update {
                $0.games["eldenring"] = .init(recipe: "eldenring", enabled: enabled, launch: .exe)
            }
        }
        return home
    }

    static func environment(_ home: TempHome, options: GameLaunch.Options = .init()) throws -> (env: [String: String], launch: GameLaunch) {
        let fake = FakeProcessRunner()
        let launch = try GameLaunch.start(try GameStore(paths: home.paths).get("eldenring"), paths: home.paths, runner: fake, options: options)
        let request = try #require(fake.requests.last { $0.arguments.contains { $0.hasSuffix("eldenring.exe") } })
        return (try #require(request.environment), launch)
    }

    @Test func laterLayersWin() {
        let built = EnvironmentBuilder.build(EnvironmentLayers(
            inherited: [:], prefix: "/p",
            rendererDllOverrides: ["a": "b"], rendererEnv: ["A": "renderer"],
            bottleEnv: ["A": "bottle", "B": "bottle"], bottleDllOverrides: ["a": "n", "b": "n"],
            recipeEnv: ["B": "recipe", "C": "recipe", "D": "recipe"], recipeDllOverrides: ["b": "b", "c": "b"],
            gameEnv: ["C": "game", "D": "game"], gameDllOverrides: ["c": "n,b"],
            cliEnv: ["D": "cli"]
        )).variables
        #expect(built["A"] == "bottle" && built["B"] == "recipe" && built["C"] == "game" && built["D"] == "cli")
        #expect(built["WINEDLLOVERRIDES"] == "a=n;b=b;c=n,b")
    }

    @Test func driverPathsComeFromThisMac() throws {
        let home = try Self.makeHome()
        let env = try Self.environment(home).env
        #expect(env["VK_DRIVER_FILES"] == home.paths.componentsDir.appendingPathComponent("vkshim/icd.json").path)
        #expect(env["TEQUILA_VK_DRIVER"] == home.paths.kosmicKrispDir("20261128_1").appendingPathComponent("libvulkan_kosmickrisp.dylib").path)
        #expect(env["VKD3D_CAPS_OVERRIDE"] == "feature_level=12.0")
    }

    /// 값을 직접 넣어 쓰던 지금의 엘든링과 레시피로 켠 엘든링이 같은 환경을 받는다
    @Test func eldenRingEnvironmentIsUnchanged() throws {
        let byRecipe = try Self.makeHome()
        let byHand = try Self.makeHome(env: [
            "MESA_KK_GPU_CAPTURE": "1", "SteamAppId": "1245620", "SteamGameId": "1245620",
            "VKD3D_CAPS_OVERRIDE": "feature_level=12.0", "TEQUILA_VK_DRIVER": "@/components/kosmickrisp/20261128_1/libvulkan_kosmickrisp.dylib",
            "VK_DRIVER_FILES": "@/components/vkshim/icd.json",
        ], dll: ["d3d10core": "b", "d3d11": "b", "dxgi": "b"], entry: false)
        var expected = try Self.environment(byHand).env
        for (key, value) in expected {
            expected[key] = value.replacingOccurrences(of: "@/", with: byRecipe.paths.home.path + "/")
                .replacingOccurrences(of: byHand.paths.home.path, with: byRecipe.paths.home.path)
        }
        #expect(try Self.environment(byRecipe).env == expected)
    }

    @Test func ownValuesWin() throws {
        let home = try Self.makeHome(env: ["VKD3D_CAPS_OVERRIDE": "mine"], dll: ["dxgi": "n"])
        let env = try Self.environment(home).env
        #expect(env["VKD3D_CAPS_OVERRIDE"] == "mine")
        #expect(env["WINEDLLOVERRIDES"]?.contains("dxgi=n;") == true || env["WINEDLLOVERRIDES"]?.hasSuffix("dxgi=n") == true)
        #expect(env["WINEDLLOVERRIDES"]?.contains("d3d11=b") == true)
    }

    @Test func offMeansOff() throws {
        #expect(try Self.environment(Self.makeHome(enabled: false)).env["VKD3D_CAPS_OVERRIDE"] == nil)
        #expect(try Self.environment(Self.makeHome(), options: .init(useRecipe: false)).env["VKD3D_CAPS_OVERRIDE"] == nil)
        #expect(try Self.environment(Self.makeHome(entry: false)).env["VKD3D_CAPS_OVERRIDE"] == nil)
    }

    @Test func missingRecipeRefusesToLaunch() throws {
        let home = try Self.makeHome()
        try FileManager.default.removeItem(at: home.paths.recipesDir)
        let error = #expect(throws: TequilaError.self) { try Self.environment(home) }
        #expect(error?.message.contains("레시피를 찾을 수 없습니다") == true)
    }

    @Test func missingShimRefusesToLaunch() throws {
        let home = try Self.makeHome()
        try FileManager.default.removeItem(at: VulkanShim.directory(paths: home.paths))
        #expect(throws: TequilaError.self) { try Self.environment(home) }
    }

    @Test func brokenStateStillLaunchesWithWarning() throws {
        let home = try Self.makeHome()
        try Data("{".utf8).write(to: home.paths.recipeStateFile)
        let (env, launch) = try Self.environment(home)
        #expect(env["VKD3D_CAPS_OVERRIDE"] == nil)
        #expect(launch.warnings.contains { $0.contains("recipe-state.json") })
        // 깨진 파일을 덮어쓰지 않는다
        #expect(throws: (any Error).self) { try RecipeStateStore(paths: home.paths).update { $0.dismissed = [] } }
        #expect(try Data(contentsOf: home.paths.recipeStateFile) == Data("{".utf8))
    }

    @Test func logNamesTheRecipe() throws {
        let home = try Self.makeHome()
        let (_, launch) = try Self.environment(home)
        let log = try String(contentsOf: try #require(launch.logFile), encoding: .utf8)
        #expect(log.contains("레시피: eldenring"))
        #expect(log.contains("  VKD3D_CAPS_OVERRIDE=feature_level=12.0"))
        #expect(FileOps.exists(home.url))
    }
}
