import Foundation

/// 켤 때 보틀 설정과 게임에 직접 넣은 값 사이에 합치는 레시피의 값
public struct RecipeLayer: Equatable, Sendable {
    public var recipe: String
    public var env: [String: String]
    public var dllOverrides: [String: String]

    /// 레시피의 값을 이 맥에 맞게 만듦 (드라이버 경로는 여기서 정함)
    public static func values(of recipe: Recipe, bottle: BottleConfig, paths: Paths) throws -> RecipeLayer {
        var env = recipe.env
        if let driver = recipe.vulkanDriver {
            guard let version = kosmicKrispVersion(for: recipe, bottle: bottle, paths: paths) else {
                throw TequilaError.environment(L("\(recipe.title)에 필요한 그래픽 드라이버 KosmicKrisp가 없습니다. `tequila recipe prepare`로 준비하세요"))
            }
            switch driver {
            case .kosmickrisp:
                env["VK_DRIVER_FILES"] = paths.kosmicKrispICD(version).path
            case .relay:
                let folder = VulkanShim.directory(paths: paths)
                let manifest = folder.appendingPathComponent(VulkanShim.manifestName)
                guard FileOps.exists(manifest), FileOps.exists(folder.appendingPathComponent(VulkanShim.fileName)) else {
                    throw TequilaError.environment(L("\(recipe.title)에 필요한 중계 드라이버가 없습니다. Tequila 앱을 한 번 열면 들어갑니다"))
                }
                env["VK_DRIVER_FILES"] = manifest.path
                env[VulkanShim.driverVariable] = paths.kosmicKrispDir(version).appendingPathComponent(KosmicKrispComponent.libraryName).path
            }
        }
        return RecipeLayer(recipe: recipe.id, env: env, dllOverrides: recipe.dllOverrides)
    }

    /// 보틀이 쓰는 버전 → 레시피가 확인한 버전 → 가장 새 버전 중 설치된 것
    static func kosmicKrispVersion(for recipe: Recipe, bottle: BottleConfig, paths: Paths) -> String? {
        [bottle.kosmicKrispVersion, recipe.needs.kosmicKrisp].compactMap { $0 }
            .first { FileOps.exists(paths.kosmicKrispICD($0)) } ?? KosmicKrispManager.newestInstalled(paths: paths)
    }

    /// 이 게임을 켤 때 합칠 값. 레시피를 안 쓰면 nil. 써야 하는데 레시피나 드라이버가 없으면 던짐:
    /// 값 없이 켜면 꺼지거나 깨진 화면이 나옴
    public static func active(for game: GameProfile, paths: Paths) throws -> RecipeLayer? {
        guard let entry = try RecipeStateStore(paths: paths).load().games[game.id], entry.enabled, entry.launch == .exe else { return nil }
        guard let recipe = RecipeStore(paths: paths).recipe(entry.recipe) else { throw missing(entry.recipe) }
        return try values(of: recipe, bottle: BottleStore(paths: paths).load(game.bottle), paths: paths)
    }

    public static func missing(_ id: String) -> TequilaError {
        .user(L("이 게임의 레시피를 찾을 수 없습니다 (\(id)). 앱을 업데이트하거나 레시피를 끄세요"))
    }
}
