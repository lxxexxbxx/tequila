import Foundation

/// 가져오기 전에 보여 줄 것 (GUI). 아무것도 바꾸지 않는다
public struct ImportPreview: Sendable {
    public struct Game: Sendable, Identifiable {
        public var name: String
        public var title: String
        public var engine: String?
        /// 이 기기의 게임 폴더 (없으면 만들 위치)
        public var destination: URL
        public var destinationExists: Bool
        /// 전송 폴더에 게임 파일이 있다
        public var hasSource: Bool
        /// 이미 등록된 게임 id
        public var registeredID: String?
        public var candidates: [ExeFinder.Candidate]
        public var ambiguous: Bool
        public var saves: Int
        public var gameSaves: Int
        public var registry: Int
        /// 보틀에 이미 있는 레지스트리 키 (update가 아니면 건너뛴다)
        public var existingRegistry: Int
        /// 전송 폴더에서 찾지 못한 세이브·레지스트리 파일
        public var missing: Int
        public var id: String { name }
    }

    public var manifest: TransferManifest
    public var games: [Game]
    public var extraSaves: Int
}

extension WindowsImporter {
    public func preview(package: URL, bottle: String) throws -> ImportPreview {
        let manifest = try TransferManifest.load(from: package)
        let existingKeys = Self.registryKeys(in: paths.prefixDir(bottle).appendingPathComponent("user.reg"))
        let profiles = (try? GameStore(paths: paths).all()) ?? []
        let home = paths.userHome.path
        let games = manifest.games.map { game -> ImportPreview.Game in
            let source = Self.gameSource(game, package: package)
            let (dest, _) = locateGameDir(game)
            let exists = FileOps.isDirectory(dest)
            let dirPrefix = HomePath.abbreviate(dest.path, home: home) + "/"
            let registered = exists ? profiles.first { $0.exe.hasPrefix(dirPrefix) || $0.exe.hasPrefix(dest.path + "/") }?.id : nil
            let scanDir = source ?? (exists ? dest : nil)
            let candidates = registered == nil ? scanDir.map { ExeFinder.candidates(in: $0, title: game.title) } ?? [] : []
            let found = { (path: String) in LenientPath.resolve(package, path) != nil }
            let missing = game.saves.filter { !found($0.package) }.count
                + game.gameSaves.filter { !found($0.package) }.count
                + game.registry.filter { !found($0.file) }.count
            return ImportPreview.Game(
                name: game.name, title: game.displayTitle, engine: game.engine, destination: dest,
                destinationExists: exists, hasSource: source != nil, registeredID: registered,
                candidates: candidates, ambiguous: ExeFinder.isAmbiguous(candidates),
                saves: game.saves.count, gameSaves: game.gameSaves.count, registry: game.registry.count,
                existingRegistry: game.registry.filter { Self.contains(existingKeys, key: $0.key) }.count,
                missing: missing
            )
        }
        return ImportPreview(manifest: manifest, games: games, extraSaves: manifest.extraSaves.count)
    }
}
