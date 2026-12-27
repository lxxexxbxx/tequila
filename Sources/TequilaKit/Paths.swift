import Foundation

/// 데이터 디렉터리($TEQUILA_HOME) 아래 경로 계산.
/// 기본 위치는 ~/Library/Application Support/tequila/ 이고 TEQUILA_HOME 환경변수로 바꿀 수 있다.
public struct Paths: Sendable, Equatable {
    public let home: URL
    /// 게임 파일을 두는 폴더. 기본 ~/games, TEQUILA_GAMES로 바꿀 수 있다.
    public let gamesDir: URL
    /// 사용자 홈. 게임 경로를 ~/ 기준으로 저장할 때 쓴다.
    public let userHome: URL

    public init(home: URL, gamesDir: URL? = nil, userHome: URL? = nil) {
        let user = (userHome ?? FileManager.default.homeDirectoryForCurrentUser).standardizedFileURL
        self.home = home.standardizedFileURL
        self.userHome = user
        self.gamesDir = (gamesDir ?? user.appendingPathComponent("games", isDirectory: true)).standardizedFileURL
    }

    /// 환경변수에서 데이터 디렉터리를 결정한다.
    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        currentDirectory: String = FileManager.default.currentDirectoryPath
    ) -> Paths {
        func directory(_ raw: String) -> URL {
            let expanded = (raw as NSString).expandingTildeInPath
            if expanded.hasPrefix("/") {
                return URL(fileURLWithPath: expanded, isDirectory: true)
            }
            return URL(fileURLWithPath: currentDirectory, isDirectory: true).appendingPathComponent(expanded, isDirectory: true)
        }
        let games = environment["TEQUILA_GAMES"].flatMap { $0.isEmpty ? nil : directory($0) }
        if let raw = environment["TEQUILA_HOME"], !raw.isEmpty {
            return Paths(home: directory(raw), gamesDir: games)
        }
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/tequila", isDirectory: true)
        return Paths(home: base, gamesDir: games)
    }

    /// 모든 보틀의 세이브 폴더가 들어 있는 ~/games/saves
    public var savesRoot: URL { gamesDir.appendingPathComponent("saves", isDirectory: true) }

    /// 보틀의 세이브 폴더. prefix의 AppData 등이 여기로 링크된다.
    public func savesDir(_ bottle: String) -> URL {
        savesRoot.appendingPathComponent(bottle, isDirectory: true)
    }

    /// 새 기기 세팅에 쓰는 설정 파일. 게임 폴더와 함께 옮기도록 게임 폴더 안에 둔다.
    public var setupFile: URL { gamesDir.appendingPathComponent("tequila-setup.json") }

    /// 게임 폴더가 없으면 만든다.
    @discardableResult
    public func ensureGamesDir() throws -> URL {
        try FileManager.default.createDirectory(at: gamesDir, withIntermediateDirectories: true)
        return gamesDir
    }

    // MARK: 전역

    public var settingsFile: URL { home.appendingPathComponent("settings.json") }
    public var gamesFile: URL { home.appendingPathComponent("games.json") }
    /// 레시피로 옮기며 값을 빼기 전의 games.json
    public var gamesBackupFile: URL { home.appendingPathComponent("games.json.before-recipes") }
    public var recipesDir: URL { home.appendingPathComponent("recipes", isDirectory: true) }
    public var recipeStateFile: URL { home.appendingPathComponent("recipe-state.json") }

    // MARK: 런타임

    public var runtimesDir: URL { home.appendingPathComponent("runtimes", isDirectory: true) }
    public func runtimeDir(_ id: String) -> URL { runtimesDir.appendingPathComponent(id, isDirectory: true) }
    public func runtimeInfoFile(_ id: String) -> URL { runtimeDir(id).appendingPathComponent("runtime.json") }

    // MARK: 컴포넌트

    public var componentsDir: URL { home.appendingPathComponent("components", isDirectory: true) }
    public var dxvkRoot: URL { componentsDir.appendingPathComponent("dxvk", isDirectory: true) }
    /// 맥용 NW.js (components/nwjs/<버전>/nwjs.app). RPG Maker MV/MZ 등 NW.js 게임을 Wine 없이 실행한다
    public var nwjsRoot: URL { componentsDir.appendingPathComponent("nwjs", isDirectory: true) }
    public func nwjsDir(_ version: String) -> URL { nwjsRoot.appendingPathComponent(version, isDirectory: true) }
    /// NW.js 게임별 작업 폴더 (이름을 고친 package.json 래퍼, 사용자 데이터)
    public func nwjsGameDir(_ id: String) -> URL { home.appendingPathComponent("nwjs-games", isDirectory: true).appendingPathComponent(id, isDirectory: true) }
    public func dxvkDir(_ version: String) -> URL { dxvkRoot.appendingPathComponent(version, isDirectory: true) }
    /// Metal 위의 Vulkan 드라이버 KosmicKrisp (components/kosmickrisp/<버전>). DXVK 2.x 이후가 쓴다
    public var kosmicKrispRoot: URL { componentsDir.appendingPathComponent("kosmickrisp", isDirectory: true) }
    public func kosmicKrispDir(_ version: String) -> URL { kosmicKrispRoot.appendingPathComponent(version, isDirectory: true) }
    public func kosmicKrispICD(_ version: String) -> URL { kosmicKrispDir(version).appendingPathComponent(KosmicKrispComponent.icdFileName) }
    /// Valve의 맥용 steamcmd (Steam 게임 윈도우 빌드 받기)
    public var mesaRoot: URL { componentsDir.appendingPathComponent("mesa", isDirectory: true) }
    public func mesaDir(_ version: String) -> URL { mesaRoot.appendingPathComponent(version, isDirectory: true) }

    public var steamcmdDir: URL { componentsDir.appendingPathComponent("steamcmd", isDirectory: true) }

    // MARK: 보틀

    public var bottlesDir: URL { home.appendingPathComponent("bottles", isDirectory: true) }
    public func bottleDir(_ name: String) -> URL { bottlesDir.appendingPathComponent(name, isDirectory: true) }
    public func bottleConfigFile(_ name: String) -> URL { bottleDir(name).appendingPathComponent("bottle.json") }
    public func prefixDir(_ name: String) -> URL { bottleDir(name).appendingPathComponent("prefix", isDirectory: true) }
    public func logsDir(_ name: String) -> URL { bottleDir(name).appendingPathComponent("logs", isDirectory: true) }

    // MARK: 캐시

    public var cacheDir: URL { home.appendingPathComponent("cache", isDirectory: true) }
    public var downloadsDir: URL { cacheDir.appendingPathComponent("downloads", isDirectory: true) }
    /// 설치 중 임시 작업 공간. 최종 위치와 같은 볼륨이라 이동이 원자적이다.
    public var tmpDir: URL { cacheDir.appendingPathComponent("tmp", isDirectory: true) }

    /// tmpDir 아래에 새 임시 디렉터리를 만든다.
    public func makeTemporaryDirectory(prefix: String) throws -> URL {
        let dir = tmpDir.appendingPathComponent("\(prefix)-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
