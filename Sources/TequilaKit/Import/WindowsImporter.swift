import Foundation

/// 윈도우에서 만든 전송 폴더를 이 기기에 들인다.
///
/// - 게임 폴더 → ~/games/<이름>
/// - 세이브 → ~/games/saves/<보틀>/<profilePath> (보틀의 AppData 등이 여기로 링크되어 있다)
/// - 레지스트리(.reg) → 보틀에 `wine regedit /S`로 넣고, wine-user.reg로 내보낸다
/// - 실행 파일을 골라 게임 프로필 등록
///
/// 이미 있는 파일은 덮어쓰지 않는다 (`replaceOlder`면 윈도우 쪽이 더 새로운 파일만 바꾸고 기존 파일은 휴지통으로).
public struct WindowsImporter: Sendable {
    let paths: Paths
    let runner: any ProcessRunner
    let trash: @Sendable (URL) throws -> Void

    public init(paths: Paths, runner: any ProcessRunner, trash: @escaping @Sendable (URL) throws -> Void = { _ = try FileOps.trash($0) }) {
        self.paths = paths
        self.runner = runner
        self.trash = trash
    }

    public struct Options: Sendable {
        public var bottle: String
        public var replaceOlder: Bool
        /// 실행 파일 후보가 여럿이고 점수가 비슷할 때 고른다. nil을 돌려주면 등록하지 않는다.
        public var chooseExe: @Sendable (_ game: TransferManifest.Game, _ candidates: [ExeFinder.Candidate]) -> ExeFinder.Candidate?

        public init(
            bottle: String, replaceOlder: Bool = false,
            chooseExe: @escaping @Sendable (TransferManifest.Game, [ExeFinder.Candidate]) -> ExeFinder.Candidate? = { _, c in c.first }
        ) {
            self.bottle = bottle
            self.replaceOlder = replaceOlder
            self.chooseExe = chooseExe
        }
    }

    public struct GameResult: Sendable, Equatable {
        public var name: String
        public var title: String
        public var gameDir: URL
        public var copiedFiles = 0
        public var skippedFiles = 0
        public var replacedFiles = 0
        public var saveFiles = 0
        public var registryKeys: [String] = []
        /// 등록(또는 이미 등록되어 있던) 게임 id
        public var gameID: String?
        public var exe: String?
        public var alreadyRegistered = false
        public var warnings: [String] = []
    }

    public struct Report: Sendable, Equatable {
        public var games: [GameResult] = []
        public var extraSaveFiles = 0
        public var registryExported = 0
    }

    public func run(package: URL, options: Options, log: @Sendable (String) -> Void = { _ in }) throws -> Report {
        let manifest = try TransferManifest.load(from: package)
        let bottles = BottleManager(paths: paths, runner: runner)
        let config = try bottles.store.load(options.bottle)
        guard FileOps.isDirectory(paths.prefixDir(config.name)) else {
            throw TequilaError.environment("보틀 \(config.name)에 prefix가 없습니다 — `tequila reset \(config.name)`")
        }
        try paths.ensureGamesDir()
        let saves = SaveManager(paths: paths, trash: trash)
        try saves.ensureLinks(bottle: config.name)
        let savesDir = saves.savesDir(config.name)

        var report = Report()
        var importedRegistry = false
        let games = GameStore(paths: paths)
        let home = paths.userHome.path

        for game in manifest.games {
            var result = GameResult(name: game.name, title: game.displayTitle, gameDir: paths.gamesDir.appendingPathComponent(game.name, isDirectory: true))

            // 1. 게임 파일. 전송 폴더에 없으면(-NoGameFiles, 또는 games/만 빼고 옮긴 경우) ~/games/<이름>에 직접 둔 것을 쓴다
            if let source = Self.gameSource(game, package: package) {
                log("\(game.displayTitle): 게임 폴더 복사 → \(HomePath.abbreviate(result.gameDir.path, home: home))")
                let r = try FileOps.mergeCopy(from: source, into: result.gameDir, replaceOlder: options.replaceOlder, trash: trash)
                result.copiedFiles = r.copied
                result.skippedFiles = r.skipped
                result.replacedFiles = r.replaced
            } else if !FileOps.isDirectory(result.gameDir) {
                result.warnings.append("게임 파일이 없어 등록하지 않았습니다 (세이브는 넣었습니다). 게임 폴더를 \(HomePath.abbreviate(result.gameDir.path, home: home))에 두고 다시 import하면 등록됩니다")
            }

            // 2. 세이브
            for save in game.saves {
                let source = package.appendingPathComponent(save.package, isDirectory: true)
                guard FileOps.isDirectory(source) else {
                    result.warnings.append("전송 폴더에 세이브가 없습니다: \(save.package)")
                    continue
                }
                log("\(game.displayTitle): 세이브 \(save.profilePath)")
                let r = try FileOps.mergeCopy(from: source, into: savesDir.appendingPathComponent(save.profilePath, isDirectory: true), replaceOlder: options.replaceOlder, trash: trash)
                result.saveFiles += r.copied + r.replaced
                result.skippedFiles += r.skipped
                result.replacedFiles += r.replaced
            }

            // 3. 레지스트리
            for reg in game.registry {
                let file = package.appendingPathComponent(reg.file)
                guard FileOps.exists(file) else {
                    result.warnings.append("전송 폴더에 레지스트리 파일이 없습니다: \(reg.file)")
                    continue
                }
                log("\(game.displayTitle): 레지스트리 \(reg.key)")
                if try importRegFile(file, config: config, bottles: bottles) {
                    result.registryKeys.append(reg.key)
                    importedRegistry = true
                } else {
                    result.warnings.append("레지스트리를 가져오지 못했습니다: \(reg.key)")
                }
            }

            // 4. 게임 프로필
            if FileOps.isDirectory(result.gameDir) {
                try register(game: game, result: &result, options: options, games: games, config: config)
            }
            report.games.append(result)
        }

        for save in manifest.extraSaves {
            let source = package.appendingPathComponent(save.package, isDirectory: true)
            guard FileOps.isDirectory(source) else { continue }
            log("추가 세이브 \(save.profilePath)")
            let r = try FileOps.mergeCopy(from: source, into: savesDir.appendingPathComponent(save.profilePath, isDirectory: true), replaceOlder: options.replaceOlder, trash: trash)
            report.extraSaveFiles += r.copied + r.replaced
        }

        if importedRegistry {
            // wineserver가 레지스트리를 user.reg에 쓴 뒤 세이브 폴더로 내보낸다
            _ = try? bottles.waitForServer(config, timeout: 30)
            report.registryExported = (try? saves.exportRegistry(bottle: config.name).changed) ?? 0
        }
        return report
    }

    /// 전송 폴더 안의 게임 폴더. 없으면 nil
    public static func gameSource(_ game: TransferManifest.Game, package: URL) -> URL? {
        guard let folder = game.folder else { return nil }
        let url = package.appendingPathComponent(folder, isDirectory: true)
        return FileOps.isDirectory(url) ? url : nil
    }

    /// 윈도우 reg export 파일(UTF-16)을 보틀에 넣는다.
    func importRegFile(_ file: URL, config: BottleConfig, bottles: BottleManager) throws -> Bool {
        let resolved = try bottles.resolve(config)
        let result = try runner.run(ProcessRequest(
            executable: resolved.wine.path, arguments: ["regedit", "/S", JapaneseFonts.zDrivePath(file.standardizedFileURL.path)],
            environment: resolved.environment.variables
        ))
        return result.succeeded
    }

    func register(game: TransferManifest.Game, result: inout GameResult, options: Options, games: GameStore, config: BottleConfig) throws {
        let profiles = try games.all()
        let home = paths.userHome.path
        let dirPrefix = HomePath.abbreviate(result.gameDir.path, home: home) + "/"
        if let existing = profiles.first(where: { $0.exe.hasPrefix(dirPrefix) || $0.exe.hasPrefix(result.gameDir.path + "/") }) {
            result.gameID = existing.id
            result.exe = existing.exe
            result.alreadyRegistered = true
            return
        }
        let candidates = ExeFinder.candidates(in: result.gameDir, title: game.title)
        guard !candidates.isEmpty else {
            result.warnings.append("실행 파일(.exe)을 찾지 못했습니다. `tequila game add`로 직접 등록하세요")
            return
        }
        let chosen = ExeFinder.isAmbiguous(candidates) ? options.chooseExe(game, candidates) : candidates[0]
        guard let chosen else {
            result.warnings.append("실행 파일을 고르지 않아 등록하지 않았습니다")
            return
        }
        let id = Identifier.unique(from: [game.title ?? "", game.name], taken: Set(profiles.map(\.id)))
        let exe = result.gameDir.appendingPathComponent(chosen.relativePath).path
        try games.add(GameProfile(id: id, title: game.displayTitle, bottle: config.name, exe: exe))
        result.gameID = id
        result.exe = HomePath.abbreviate(exe, home: home)
        if game.engine == "unity" || game.engine == "unreal", config.renderer != .dxvk {
            result.warnings.append("\(game.engine!) 게임은 대개 DirectX 11 이상이라 DXVK가 필요합니다: tequila renderer \(config.name) dxvk")
        }
    }
}
