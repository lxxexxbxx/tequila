import Foundation

/// 윈도우에서 만든 전송 폴더를 이 기기에 들임
///
/// - 게임 폴더 → ~/games/<이름>
/// - 세이브 → ~/games/saves/<보틀>/<profilePath> (보틀의 AppData 등이 여기로 링크되어 있음)
/// - 레지스트리(.reg) → 보틀에 `wine regedit /S`로 넣고, wine-user.reg로 내보냄
/// - 실행 파일을 골라 게임 프로필 등록
///
/// 이미 있는 파일은 덮어쓰지 않음 (`replaceOlder`면 윈도우 쪽이 더 새로운 파일만 바꾸고 기존 파일은 휴지통으로).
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
        /// 실행 파일 후보가 여럿이고 점수가 비슷할 때 고름. nil을 돌려주면 등록하지 않음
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
        /// 보틀에 이미 있어 넣지 않은 레지스트리 키 (--update면 덮어씀)
        public var registrySkipped: [String] = []
        /// 게임 폴더 안에 넣은 세이브 파일 수 (RPG Maker www/save 등)
        public var gameSaveFiles = 0
        /// 게임 폴더를 ~/games/<이름>이 아닌 곳(~/games/RJ.../<이름> 등)에서 찾았음
        public var foundElsewhere = false
        /// 등록(또는 이미 등록되어 있던) 게임 id
        public var gameID: String?
        public var exe: String?
        public var alreadyRegistered = false
        /// 새로 등록한 게임의 실행 방식 (NW.js 게임이면 맥용 NW.js)
        public var launcher: GameLauncher = .wine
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
            throw TequilaError.environment(L("보틀 \(config.name)에 prefix가 없습니다. `tequila reset \(config.name)`"))
        }
        try paths.ensureGamesDir()
        let saves = SaveManager(paths: paths, trash: trash)
        try saves.ensureLinks(bottle: config.name)
        let savesDir = saves.savesDir(config.name)

        var report = Report()
        var importedRegistry = false
        let games = GameStore(paths: paths)
        let home = paths.userHome.path

        let userReg = paths.prefixDir(config.name).appendingPathComponent("user.reg")
        let existingKeys = Self.registryKeys(in: userReg)

        for game in manifest.games {
            let located = locateGameDir(game)
            var result = GameResult(name: game.name, title: game.displayTitle, gameDir: located.url)
            result.foundElsewhere = located.nested

            // 1. 게임 파일. 전송 폴더에 없으면(-NoGameFiles, 또는 games/만 빼고 옮긴 경우) ~/games에 직접 둔 것을 씀
            if let source = Self.gameSource(game, package: package) {
                log(L("\(game.displayTitle): 게임 폴더 복사 → \(HomePath.abbreviate(result.gameDir.path, home: home))"))
                let r = try FileOps.mergeCopy(from: source, into: result.gameDir, replaceOlder: options.replaceOlder, trash: trash)
                result.copiedFiles = r.copied
                result.skippedFiles = r.skipped
                result.replacedFiles = r.replaced
            } else if located.nested {
                log(L("\(game.displayTitle): 게임 폴더 \(HomePath.abbreviate(result.gameDir.path, home: home))"))
            }
            let hasGameDir = FileOps.isDirectory(result.gameDir)

            // 2. 세이브 (보틀 사용자 폴더)
            for save in game.saves {
                guard let source = LenientPath.resolve(package, save.package), FileOps.isDirectory(source) else {
                    result.warnings.append(L("전송 폴더에 세이브가 없습니다: \(save.package)"))
                    continue
                }
                log(L("\(game.displayTitle): 세이브 \(save.profilePath)"))
                let r = try FileOps.mergeCopy(from: source, into: savesDir.appendingPathComponent(save.profilePath, isDirectory: true), replaceOlder: options.replaceOlder, trash: trash)
                result.saveFiles += r.copied + r.replaced
                result.skippedFiles += r.skipped
                result.replacedFiles += r.replaced
            }

            // 3. 게임 폴더 안 세이브
            var missedGameSaves = 0
            for save in game.gameSaves {
                guard let source = LenientPath.resolve(package, save.package), FileOps.exists(source) else {
                    result.warnings.append(L("전송 폴더에 세이브가 없습니다: \(save.package)"))
                    continue
                }
                guard hasGameDir else { missedGameSaves += 1; continue }
                let target = result.gameDir.appendingPathComponent(save.path, isDirectory: !save.isFile)
                log(L("\(game.displayTitle): 게임 폴더 안 세이브 \(save.path)"))
                let r = FileOps.isDirectory(source)
                    ? try FileOps.mergeCopy(from: source, into: target, replaceOlder: options.replaceOlder, trash: trash)
                    : try FileOps.mergeCopyFile(from: source, to: target, replaceOlder: options.replaceOlder, trash: trash)
                result.gameSaveFiles += r.copied + r.replaced
                result.skippedFiles += r.skipped
                result.replacedFiles += r.replaced
            }

            // 4. 레지스트리. 보틀에 이미 있는 키는 (맥에서 플레이한 기록일 수 있으니) --update가 아니면 건드리지 않음
            for reg in game.registry {
                guard let file = LenientPath.resolve(package, reg.file), FileOps.exists(file) else {
                    result.warnings.append(L("전송 폴더에 레지스트리 파일이 없습니다: \(reg.file)"))
                    continue
                }
                if !options.replaceOlder, Self.contains(existingKeys, key: reg.key) {
                    result.registrySkipped.append(reg.key)
                    continue
                }
                log(L("\(game.displayTitle): 레지스트리 \(reg.key)"))
                if try importRegFile(file, config: config, bottles: bottles) {
                    result.registryKeys.append(reg.key)
                    importedRegistry = true
                } else {
                    result.warnings.append(L("레지스트리를 가져오지 못했습니다: \(reg.key)"))
                }
            }

            // 5. 게임 프로필
            if hasGameDir {
                try register(game: game, result: &result, options: options, games: games, config: config)
            } else {
                var message = L("게임 폴더를 찾지 못해 등록하지 않았습니다")
                if result.saveFiles > 0 || !result.registryKeys.isEmpty {
                    message += L(" (세이브는 넣었습니다)")
                } else if result.skippedFiles > 0 || !result.registrySkipped.isEmpty {
                    message += L(" (세이브는 이미 들어 있습니다)")
                }
                if missedGameSaves > 0 { message += L(". 게임 폴더 안에 들어갈 세이브 \(missedGameSaves)개는 넣지 못했습니다") }
                message += L(". 게임을 \(HomePath.abbreviate(result.gameDir.path, home: home)) (또는 ~/games/<아무 폴더>/\(game.name))에 두고 다시 import하세요")
                result.warnings.append(message)
            }
            report.games.append(result)
        }

        for save in manifest.extraSaves {
            guard let source = LenientPath.resolve(package, save.package), FileOps.isDirectory(source) else { continue }
            log(L("추가 세이브 \(save.profilePath)"))
            let r = try FileOps.mergeCopy(from: source, into: savesDir.appendingPathComponent(save.profilePath, isDirectory: true), replaceOlder: options.replaceOlder, trash: trash)
            report.extraSaveFiles += r.copied + r.replaced
        }

        if importedRegistry {
            // wineserver가 레지스트리를 user.reg에 쓴 뒤 세이브 폴더로 내보냄
            _ = try? bottles.waitForServer(config, timeout: 30)
            report.registryExported = (try? saves.exportRegistry(bottle: config.name).changed) ?? 0
        }
        return report
    }

    /// 전송 폴더 안의 게임 폴더. 없으면 nil
    public static func gameSource(_ game: TransferManifest.Game, package: URL) -> URL? {
        guard let folder = game.folder, let url = LenientPath.resolve(package, folder) else { return nil }
        return FileOps.isDirectory(url) ? url : nil
    }

    /// 이 기기의 게임 폴더. ~/games/<이름> → ~/games/*/<이름> → ~/games/*/*/<이름> 순으로 찾음
    /// (DLsite에서 다시 받아 ~/games/RJ01234567/<이름>에 푼 경우). 못 찾으면 ~/games/<이름> (nested=false, 없는 폴더)
    public func locateGameDir(_ game: TransferManifest.Game) -> (url: URL, nested: Bool) {
        let root = paths.gamesDir
        if let direct = LenientPath.child(of: root, named: game.name), FileOps.isDirectory(direct) {
            return (direct, false)
        }
        let level1 = Self.subdirectories(root).filter { $0.standardizedFileURL != paths.savesRoot.standardizedFileURL }
        let level2 = level1.flatMap(Self.subdirectories)
        for level in [level1, level2] {
            let hits = level.compactMap { LenientPath.child(of: $0, named: game.name) }.filter(FileOps.isDirectory)
            if hits.count == 1 { return (hits[0], true) }
            if hits.count > 1 { break }
        }
        // 이름이 다르면 게임 폴더 안 세이브의 위치로 찾음. 윈도우 `예시 게임 하나/Game_KR/Game_KR/www/save`
        // ↔ 맥 `~/games/RJ01000002/Game_KR/Game_KR/www`. `www`처럼 흔한 한 단계 경로는 쓰지 않음
        let markers = game.gameSaves
            .map { ($0.path as NSString).deletingLastPathComponent }
            .filter { $0.split(separator: "/").count >= 2 }
        if !markers.isEmpty {
            let hits = (level1 + level2).filter { dir in
                markers.allSatisfy { LenientPath.resolve(dir, $0).map(FileOps.isDirectory) ?? false }
            }
            if hits.count == 1 { return (hits[0], true) }
        }
        return (root.appendingPathComponent(game.name, isDirectory: true), false)
    }

    /// 숨김 폴더와 링크를 뺀 하위 폴더. 경로는 dir에 이름을 붙여 만듦 (/private 같은 실제 경로로 바뀌지 않게)
    static func subdirectories(_ dir: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { !$0.hasPrefix(".") }.sorted().map { dir.appendingPathComponent($0, isDirectory: true) }.filter {
            let v = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            return v?.isDirectory == true && v?.isSymbolicLink != true
        }
    }

    /// user.reg에 있는 키 이름 (소문자, `Software\회사\제품` 형태, 백슬래시 하나)
    public static func registryKeys(in userReg: URL) -> Set<String> {
        guard let text = try? String(contentsOf: userReg, encoding: .utf8) else { return [] }
        return Set(WineRegistryFile(parsing: text).sections.map { $0.displayName.lowercased() })
    }

    /// `HKCU\Software\회사\제품`이나 그 하위 키가 보틀에 있는지
    public static func contains(_ keys: Set<String>, key: String) -> Bool {
        var k = key.lowercased()
        for prefix in ["hkey_current_user\\", "hkcu\\"] where k.hasPrefix(prefix) { k = String(k.dropFirst(prefix.count)) }
        return keys.contains(k) || keys.contains { $0.hasPrefix(k + "\\") }
    }

    /// 윈도우 reg export 파일(UTF-16)을 보틀에 넣음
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
            result.warnings.append(L("실행 파일(.exe)을 찾지 못했습니다. `tequila game add`로 직접 등록하세요"))
            return
        }
        let chosen = ExeFinder.isAmbiguous(candidates) ? options.chooseExe(game, candidates) : candidates[0]
        guard let chosen else {
            result.warnings.append(L("실행 파일을 고르지 않아 등록하지 않았습니다"))
            return
        }
        // 제목이 한글·일본어뿐이면 영문 id를 못 만드니, ~/games/RJ01234567/<이름>에서 찾았으면 RJ 번호를 씀
        var names = [game.title ?? "", game.name]
        if result.foundElsewhere {
            names.append(result.gameDir.lastPathComponent)
            let parent = result.gameDir.deletingLastPathComponent()
            if parent.standardizedFileURL != paths.gamesDir.standardizedFileURL { names.append(parent.lastPathComponent) }
        }
        let id = Identifier.unique(from: names, taken: Set(profiles.map(\.id)))
        let exe = result.gameDir.appendingPathComponent(chosen.relativePath).path
        // NW.js 게임(RPG Maker MV/MZ 등)은 윈도우 버전 32비트 NW.js가 Wine에서 죽으므로 맥용 NW.js로 실행함
        let launcher: GameLauncher = NWJSApp.appDirectory(forExe: exe) != nil ? .nwjs : .wine
        try games.add(GameProfile(id: id, title: game.displayTitle, bottle: config.name, exe: exe, launcher: launcher))
        result.gameID = id
        result.exe = HomePath.abbreviate(exe, home: home)
        result.launcher = launcher
        if launcher == .wine, game.engine == "unity" || game.engine == "unreal", config.renderer == .wined3d {
            result.warnings.append(L("\(game.engine!) 게임은 대개 DirectX 11 이상이라 DXVK가 필요합니다: tequila renderer \(config.name) dxvk"))
        }
    }
}
