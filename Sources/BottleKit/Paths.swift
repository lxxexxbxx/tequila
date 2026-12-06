import Foundation

/// 데이터 디렉터리($BOTTLE_HOME) 아래 경로 계산.
/// 기본 위치는 ~/Library/Application Support/bottle/ 이고 BOTTLE_HOME 환경변수로 바꿀 수 있다.
public struct Paths: Sendable, Equatable {
    public let home: URL

    public init(home: URL) {
        self.home = home.standardizedFileURL
    }

    /// 환경변수에서 데이터 디렉터리를 결정한다.
    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        currentDirectory: String = FileManager.default.currentDirectoryPath
    ) -> Paths {
        if let raw = environment["BOTTLE_HOME"], !raw.isEmpty {
            let expanded = (raw as NSString).expandingTildeInPath
            let url: URL
            if expanded.hasPrefix("/") {
                url = URL(fileURLWithPath: expanded, isDirectory: true)
            } else {
                url = URL(fileURLWithPath: currentDirectory, isDirectory: true)
                    .appendingPathComponent(expanded, isDirectory: true)
            }
            return Paths(home: url)
        }
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/bottle", isDirectory: true)
        return Paths(home: base)
    }

    // MARK: 전역

    public var settingsFile: URL { home.appendingPathComponent("settings.json") }
    public var gamesFile: URL { home.appendingPathComponent("games.json") }

    // MARK: 런타임

    public var runtimesDir: URL { home.appendingPathComponent("runtimes", isDirectory: true) }
    public func runtimeDir(_ id: String) -> URL { runtimesDir.appendingPathComponent(id, isDirectory: true) }
    public func runtimeInfoFile(_ id: String) -> URL { runtimeDir(id).appendingPathComponent("runtime.json") }

    // MARK: 컴포넌트

    public var componentsDir: URL { home.appendingPathComponent("components", isDirectory: true) }
    public var dxvkRoot: URL { componentsDir.appendingPathComponent("dxvk", isDirectory: true) }
    public func dxvkDir(_ version: String) -> URL { dxvkRoot.appendingPathComponent(version, isDirectory: true) }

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
