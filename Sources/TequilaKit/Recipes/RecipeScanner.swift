import Foundation

/// 보틀에 설치된, 레시피가 있는 게임
public struct InstalledRecipeGame: Equatable, Sendable {
    public var recipe: Recipe
    public var bottle: String
    /// Windows 경로
    public var exe: String
}

/// 설치된 게임을 레시피와 맞춘다. 작은 파일 몇 개만 읽고 프로세스를 실행하지 않는다
public struct RecipeScanner: Sendable {
    let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    /// 모든 보틀의 Steam 라이브러리와 클라이언트에서 찾는다
    public func installed(_ recipes: [Recipe]) -> [InstalledRecipeGame] {
        BottleStore(paths: paths).all().flatMap { installed(recipes, in: $0.name) }
    }

    public func installed(_ recipes: [Recipe], in bottle: String) -> [InstalledRecipeGame] {
        let libraries = steamLibraries(in: bottle)
        return recipes.compactMap { recipe in
            if let appid = recipe.match.steamAppId {
                for library in libraries {
                    let folder = Self.hostPath(library, bottle: bottle, paths: paths)
                    // 4 = 다 받음. 업데이트가 있어도(6) 켤 수 있고, 받는 중(1026)에는 이 비트가 없다
                    guard let manifest = SteamCMD.manifest(in: folder, appid: appid), manifest.stateFlags & 4 != 0,
                          let name = manifest.installDir, !name.isEmpty else { continue }
                    let exe = library + #"\steamapps\common\"# + name + "\\" + recipe.match.exe.replacingOccurrences(of: "/", with: "\\")
                    if FileOps.exists(Self.hostPath(exe, bottle: bottle, paths: paths)) {
                        return InstalledRecipeGame(recipe: recipe, bottle: bottle, exe: exe)
                    }
                }
            } else if let client = ClientApp.known.first(where: { $0.id == recipe.match.client }), client.isInstalled(in: bottle, paths: paths),
                      FileOps.exists(Self.hostPath(recipe.match.exe, bottle: bottle, paths: paths)) {
                return InstalledRecipeGame(recipe: recipe, bottle: bottle, exe: recipe.match.exe)
            }
            return nil
        }
    }

    /// 이 보틀의 Steam 라이브러리 폴더 (Windows 경로). Steam이 없으면 비어 있다
    func steamLibraries(in bottle: String) -> [String] {
        let steam = Self.hostPath(SteamClient.windowsExe, bottle: bottle, paths: paths)
        guard FileOps.exists(steam) else { return [] }
        let main = String(SteamClient.windowsExe.dropLast(#"\steam.exe"#.count))
        let vdf = (try? String(contentsOf: steam.deletingLastPathComponent().appendingPathComponent("steamapps/libraryfolders.vdf"), encoding: .utf8)) ?? ""
        return [main] + Self.libraryPaths(vdf: vdf).filter { $0.caseInsensitiveCompare(main) != .orderedSame }
    }

    /// libraryfolders.vdf의 "path" 값들
    static func libraryPaths(vdf: String) -> [String] {
        vdf.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "\"", omittingEmptySubsequences: false)
            guard parts.count >= 5, parts[1] == "path" else { return nil }
            var path = String(parts[3]).replacingOccurrences(of: "\\\\", with: "\\")
            while path.hasSuffix("\\") { path.removeLast() }
            return path.isEmpty ? nil : path
        }
    }

    /// 이 게임에 맞는 레시피. 등록된 exe가 설치된 레시피 게임이거나, SteamCMD로 받은 폴더에 같은 매니페스트가 있을 때
    public func recipe(for game: GameProfile, in recipes: [Recipe]) -> Recipe? {
        let target = key(game.exe, bottle: game.bottle)
        if let found = installed(recipes, in: game.bottle).first(where: { key($0.exe, bottle: game.bottle) == target }) { return found.recipe }
        return recipes.first { recipe in
            guard let appid = recipe.match.steamAppId, target.hasSuffix("/" + recipe.match.exe.lowercased()) else { return false }
            let exe = Self.hostPath(game.exe, bottle: game.bottle, paths: paths)
            var folder = exe
            for _ in recipe.match.exe.split(separator: "/") { folder.deleteLastPathComponent() }
            return FileOps.exists(exe) && SteamCMD.manifest(in: folder, appid: appid) != nil
        }
    }

    /// 같은 파일인지 비교할 값: 실제 맥 경로, 대소문자 무시
    func key(_ exe: String, bottle: String) -> String {
        Self.hostPath(exe, bottle: bottle, paths: paths).resolvingSymlinksInPath().path.lowercased()
    }

    /// 게임의 실행 파일이 이 맥에 있나. Steam이나 STOVE에서 지운 게임의 아이콘을 숨길 때 쓴다
    public static func isInstalled(_ game: GameProfile, paths: Paths) -> Bool {
        FileOps.exists(hostPath(game.exe, bottle: game.bottle, paths: paths))
    }

    /// 게임 프로필의 exe(맥 경로, ~, Windows 경로)를 맥 경로로. C: 말고 다른 드라이브는 dosdevices를 거친다
    public static func hostPath(_ exe: String, bottle: String, paths: Paths) -> URL {
        guard ExecutableTarget.isWindowsPath(exe) else { return URL(fileURLWithPath: HomePath.expand(exe, home: paths.userHome.path)) }
        let drive = exe.prefix(1).lowercased()
        if drive == "c" { return ClientCapture.hostPath(exe, bottle: bottle, paths: paths) }
        let rest = exe.dropFirst(2).replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return paths.prefixDir(bottle).appendingPathComponent("dosdevices/\(drive):").appendingPathComponent(rest)
    }
}
