import Foundation

/// 윈도우의 scripts/windows/tequila-export.ps1이 만드는 전송 폴더의 manifest.json.
///
/// ```
/// <전송 폴더>/
///   manifest.json
///   games/<이름>/...                      게임 폴더
///   saves/g01-1/...                       세이브 (manifest의 profilePath = AppData/LocalLow/회사/게임 등)
///   saves/extra-1/...                     -Extra로 지정한 세이브
///   gamesaves/g01-1/...                   게임 폴더 안 세이브 (www/save 등)
///   registry/g01-1.reg                    reg export 결과 (UTF-16)
/// ```
/// 예전 스크립트는 `saves/<이름>/<profilePath>`, `registry/<이름>-<n>.reg`처럼 이름을 썼음. 어느 쪽이든 manifest의 경로를 따름
public struct TransferManifest: Codable, Equatable, Sendable {
    public static let format = "tequila-transfer"
    public static let fileName = "manifest.json"

    public struct Save: Codable, Equatable, Sendable {
        /// 윈도우 사용자 폴더 기준 경로 (AppData/LocalLow/SampleDev/Game). 맥의 ~/games/saves/<보틀>/ 아래 같은 경로로 감
        public var profilePath: String
        /// 전송 폴더 안 위치
        public var package: String
        public var reason: String?
        public var bytes: Int64?

        public init(profilePath: String, package: String, reason: String? = nil, bytes: Int64? = nil) {
            self.profilePath = profilePath
            self.package = package
            self.reason = reason
            self.bytes = bytes
        }
    }

    public struct RegistryExport: Codable, Equatable, Sendable {
        public var key: String
        public var file: String
        public var reason: String?

        public init(key: String, file: String, reason: String? = nil) {
            self.key = key
            self.file = file
            self.reason = reason
        }
    }

    /// 게임 폴더 안에 있는 세이브 (RPG Maker www/save 등). 게임 파일 없이 옮길 때를 위해 따로 담음
    public struct GameSave: Codable, Equatable, Sendable {
        /// 게임 폴더 기준 경로 (www/save, Save01.rvdata2 등)
        public var path: String
        public var package: String
        public var isFile: Bool
        public var bytes: Int64?

        public init(path: String, package: String, isFile: Bool = false, bytes: Int64? = nil) {
            self.path = path
            self.package = package
            self.isFile = isFile
            self.bytes = bytes
        }

        enum CodingKeys: String, CodingKey { case path, package, isFile, bytes }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            path = try c.decode(String.self, forKey: .path)
            package = try c.decode(String.self, forKey: .package)
            isFile = try c.decodeIfPresent(Bool.self, forKey: .isFile) ?? false
            bytes = try c.decodeIfPresent(Int64.self, forKey: .bytes)
        }
    }

    public struct Game: Codable, Equatable, Sendable {
        /// 맥의 ~/games/<name> 폴더 이름
        public var name: String
        public var title: String?
        /// unity, renpy, unreal, nwjs, rpgmaker-vxace, wolfrpg, unknown
        public var engine: String?
        /// 전송 폴더 안 게임 폴더. nil이면 게임 파일 없이 세이브만 (-NoGameFiles)
        public var folder: String?
        public var sourcePath: String?
        public var saves: [Save]
        public var gameSaves: [GameSave]
        public var registry: [RegistryExport]

        public init(name: String, title: String? = nil, engine: String? = nil, folder: String? = nil, sourcePath: String? = nil, saves: [Save] = [], gameSaves: [GameSave] = [], registry: [RegistryExport] = []) {
            self.name = name
            self.title = title
            self.engine = engine
            self.folder = folder
            self.sourcePath = sourcePath
            self.saves = saves
            self.gameSaves = gameSaves
            self.registry = registry
        }

        enum CodingKeys: String, CodingKey { case name, title, engine, folder, sourcePath, saves, gameSaves, registry }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            title = try c.decodeIfPresent(String.self, forKey: .title)
            engine = try c.decodeIfPresent(String.self, forKey: .engine)
            folder = try c.decodeIfPresent(String.self, forKey: .folder)
            sourcePath = try c.decodeIfPresent(String.self, forKey: .sourcePath)
            saves = try c.decodeIfPresent([Save].self, forKey: .saves) ?? []
            gameSaves = try c.decodeIfPresent([GameSave].self, forKey: .gameSaves) ?? []
            registry = try c.decodeIfPresent([RegistryExport].self, forKey: .registry) ?? []
        }

        public var displayTitle: String { title?.isEmpty == false ? title! : name }
    }

    public var format: String
    public var version: Int
    public var createdAt: String?
    public var games: [Game]
    public var extraSaves: [Save]

    public init(version: Int = 1, createdAt: String? = nil, games: [Game] = [], extraSaves: [Save] = []) {
        self.format = Self.format
        self.version = version
        self.createdAt = createdAt
        self.games = games
        self.extraSaves = extraSaves
    }

    enum CodingKeys: String, CodingKey { case format, version, createdAt, games, extraSaves }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(String.self, forKey: .format)
        version = try c.decode(Int.self, forKey: .version)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        games = try c.decodeIfPresent([Game].self, forKey: .games) ?? []
        extraSaves = try c.decodeIfPresent([Save].self, forKey: .extraSaves) ?? []
    }

    /// 전송 폴더의 manifest.json을 읽고 경로를 검사함
    public static func load(from package: URL) throws -> TransferManifest {
        let url = package.appendingPathComponent(fileName)
        guard FileOps.exists(url) else {
            throw TequilaError.user(L("전송 폴더가 아닙니다 (manifest.json 없음): \(package.path), 윈도우에서 scripts/windows/tequila-export.ps1로 만드세요"))
        }
        var data = try Data(contentsOf: url)
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { data = data.dropFirst(3) }
        let manifest: TransferManifest
        do {
            manifest = try JSONDecoder().decode(TransferManifest.self, from: data)
        } catch {
            throw TequilaError.user(L("manifest.json을 읽지 못했습니다: \(error)"))
        }
        guard manifest.format == format else { throw TequilaError.user(L("tequila 전송 폴더가 아닙니다 (format=\(manifest.format))")) }
        guard manifest.version == 1 else { throw TequilaError.user(L("지원하지 않는 전송 폴더 버전입니다: \(manifest.version)")) }
        try manifest.validate()
        return manifest
    }

    /// 전송 폴더 밖이나 세이브 폴더 밖으로 쓰는 경로를 막음
    public func validate() throws {
        for game in games {
            try Self.checkRelative(game.name, what: L("게임 이름"), singleComponent: true)
            if let folder = game.folder { try Self.checkRelative(folder, what: L("게임 폴더")) }
            for save in game.saves { try Self.checkSave(save) }
            for reg in game.registry { try Self.checkRelative(reg.file, what: L("레지스트리 파일")) }
            for save in game.gameSaves {
                try Self.checkRelative(save.package, what: L("게임 폴더 안 세이브"))
                try Self.checkRelative(save.path, what: L("게임 폴더 안 세이브 위치"))
            }
        }
        for save in extraSaves { try Self.checkSave(save) }
    }

    static func checkSave(_ save: Save) throws {
        try checkRelative(save.package, what: L("세이브"))
        try checkRelative(save.profilePath, what: L("세이브 위치"))
        let first = save.profilePath.split(separator: "/").first.map(String.init) ?? ""
        guard SaveManager.linkedFolders.contains(first) else {
            throw TequilaError.user(L("세이브 위치는 \(SaveManager.linkedFolders.joined(separator: ", ")) 아래여야 합니다: \(save.profilePath)"))
        }
    }

    static func checkRelative(_ path: String, what: String, singleComponent: Bool = false) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        let bad = path.isEmpty || path.hasPrefix("/") || path.contains("\\")
            || parts.contains { $0.isEmpty || $0 == "." || $0 == ".." }
            || (singleComponent && parts.count != 1)
        if bad { throw TequilaError.user(L("manifest.json의 \(what) 경로가 올바르지 않습니다: \(path)")) }
    }
}
