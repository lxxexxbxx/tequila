import Foundation

/// Valve의 맥용 steamcmd로 Steam 게임의 윈도우 빌드를 받는다.
///
/// 윈도우 Steam 클라이언트는 Wine(맥 드라이버)에서 창이 빈 화면이라 쓸 수 없다 (docs/NOTES.md).
/// steamcmd는 x86_64 맥 프로그램(Rosetta)이고, `+@sSteamCmdForcePlatformType windows`를 주면 윈도우 depot을 받는다.
/// 로그인(비밀번호·Steam Guard)은 사용자가 터미널에서 직접 한다. 한 번 로그인하면 steamcmd가
/// `~/Library/Application Support/Steam`에 로그인 정보를 남겨 다음부터는 계정 이름만으로 된다.
public struct SteamCMD: Sendable {
    public static let archiveURL = URL(string: "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_osx.tar.gz")!
    static func storeURL(_ appid: Int) -> URL {
        URL(string: "https://store.steampowered.com/api/appdetails?appids=\(appid)&l=english")!
    }

    let paths: Paths
    let runner: any ProcessRunner
    let fetch: @Sendable (URL) throws -> Data
    let download: @Sendable (URL, URL) throws -> Void

    public init(
        paths: Paths, runner: any ProcessRunner,
        fetch: @escaping @Sendable (URL) throws -> Data = NWJSManager.fetchData,
        download: @escaping @Sendable (URL, URL) throws -> Void = { try Downloader.download(from: $0, to: $1) { _, _ in } }
    ) {
        self.paths = paths
        self.runner = runner
        self.fetch = fetch
        self.download = download
    }

    public var script: URL { paths.steamcmdDir.appendingPathComponent("steamcmd.sh") }
    public var isInstalled: Bool { FileOps.exists(script) }

    /// 받아서 components/steamcmd에 푼다. 이미 있으면 그대로. 자체 업데이트는 처음 실행할 때 steamcmd가 한다.
    public func install(log: @Sendable (String) -> Void = { _ in }) throws {
        if isInstalled {
            log("steamcmd가 이미 설치되어 있습니다: \(paths.steamcmdDir.path)")
            return
        }
        let archive = paths.downloadsDir.appendingPathComponent(Self.archiveURL.lastPathComponent)
        log("내려받는 중: \(Self.archiveURL.absoluteString)")
        try download(Self.archiveURL, archive)
        defer { FileOps.removeTemporary(archive) }
        let tmp = try paths.makeTemporaryDirectory(prefix: "steamcmd")
        defer { FileOps.removeTemporary(tmp) }
        let result = try runner.run(ProcessRequest(executable: "/usr/bin/tar", arguments: ["-xzf", archive.path, "-C", tmp.path]))
        guard result.succeeded else {
            throw TequilaError.environment("steamcmd 압축 해제 실패: \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        guard FileOps.exists(tmp.appendingPathComponent("steamcmd.sh")) else {
            throw TequilaError.environment("내려받은 파일에 steamcmd.sh가 없습니다")
        }
        let fm = FileManager.default
        try fm.createDirectory(at: paths.steamcmdDir, withIntermediateDirectories: true)
        for item in try fm.contentsOfDirectory(atPath: tmp.path) {
            let dest = paths.steamcmdDir.appendingPathComponent(item)
            if FileOps.exists(dest) { FileOps.removeTemporary(dest) }
            try fm.moveItem(at: tmp.appendingPathComponent(item), to: dest)
        }
        log("steamcmd 설치: \(paths.steamcmdDir.path)")
    }

    /// steamcmd를 터미널에 붙여 실행한다 (비밀번호·Steam Guard 입력이 필요할 수 있다). 종료 코드를 돌려준다.
    public func runInteractive(_ arguments: [String]) throws -> Int32 {
        guard isInstalled else { throw TequilaError.user("steamcmd가 없습니다: tequila steam install") }
        let handle = try runner.start(ProcessRequest(
            executable: script.path, arguments: arguments, currentDirectory: paths.steamcmdDir.path, output: .inherit
        ))
        return handle.wait()
    }

    // MARK: 인자

    /// Steam 계정 이름 규칙 (영문, 숫자, _). `+` 명령이 끼어들지 않게 확인한다.
    public static func validateAccount(_ account: String) throws {
        let ok = !account.isEmpty && account.count <= 64 && account.unicodeScalars.allSatisfy {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "_"
        }
        guard ok else { throw TequilaError.user("Steam 계정 이름이 올바르지 않습니다: '\(account)' (영문, 숫자, _)") }
    }

    public static func loginArguments(account: String) -> [String] {
        ["+login", account, "+quit"]
    }

    /// 플랫폼과 설치 위치는 +login보다 앞에 와야 적용된다
    public static func appUpdateArguments(appid: Int, installDir: URL, account: String, validate: Bool) -> [String] {
        ["+@sSteamCmdForcePlatformType", "windows", "+force_install_dir", installDir.path, "+login", account,
         "+app_update", String(appid)] + (validate ? ["validate"] : []) + ["+quit"]
    }

    // MARK: 상점 정보

    public struct StoreInfo: Equatable, Sendable {
        public var name: String
        public var windows: Bool
    }

    /// 상점 API에서 이름과 윈도우 지원 여부. 지역 제한·삭제된 앱 등으로 없으면 nil
    public func storeInfo(appid: Int) -> StoreInfo? {
        guard let data = try? fetch(Self.storeURL(appid)) else { return nil }
        return Self.parseStoreInfo(data, appid: appid)
    }

    static func parseStoreInfo(_ data: Data, appid: Int) -> StoreInfo? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = json[String(appid)] as? [String: Any], entry["success"] as? Bool == true,
              let detail = entry["data"] as? [String: Any], let name = detail["name"] as? String
        else { return nil }
        let windows = (detail["platforms"] as? [String: Any])?["windows"] as? Bool ?? true
        return StoreInfo(name: name, windows: windows)
    }

    // MARK: 설치 위치

    /// 게임을 받는 폴더 ~/games/steam
    public var libraryDir: URL { paths.gamesDir.appendingPathComponent("steam", isDirectory: true) }

    /// 제목을 폴더 이름으로 (경로 구분자 등만 바꾼다)
    public static func folderName(_ title: String, appid: Int) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        var name = String(String.UnicodeScalarView(title.unicodeScalars.map { bad.contains($0) ? "_" : $0 }))
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        return name.isEmpty ? "app-\(appid)" : name
    }

    /// 이미 받은 적 있는 폴더 (~/games/steam/*/steamapps/appmanifest_<appid>.acf)
    public func installedDirectory(appid: Int) -> URL? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: libraryDir.path)) ?? []
        return names.sorted()
            .map { libraryDir.appendingPathComponent($0, isDirectory: true) }
            .first { FileOps.exists(Self.manifestURL(in: $0, appid: appid)) }
    }

    /// steamcmd는 +force_install_dir의 폴더 이름을 소문자로 만든다 (Sample-Game → sample-game).
    /// 대소문자만 다른 폴더가 있으면 원래 이름으로 바꾼다. 대소문자를 구분하는 볼륨이면 그 폴더를 돌려준다
    @discardableResult
    public static func restoreFolderCase(_ dir: URL) -> URL {
        let parent = dir.deletingLastPathComponent()
        let wanted = dir.lastPathComponent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? []
        if names.contains(wanted) { return dir }
        guard let actual = names.first(where: { $0.lowercased() == wanted.lowercased() }) else { return dir }
        let from = parent.appendingPathComponent(actual, isDirectory: true)
        let tmp = parent.appendingPathComponent(".\(wanted).tequila-rename", isDirectory: true)
        do {
            try FileManager.default.moveItem(at: from, to: tmp)
            try FileManager.default.moveItem(at: tmp, to: dir)
            return dir
        } catch {
            if FileOps.exists(tmp), !FileOps.exists(from) { try? FileManager.default.moveItem(at: tmp, to: from) }
            return from
        }
    }

    // MARK: 설치 결과

    public struct AppManifest: Equatable, Sendable {
        public var appid: Int
        public var name: String?
        public var stateFlags: Int
        public var buildID: String?
        /// steamapps/common 아래 폴더 이름
        public var installDir: String?
        /// StateFlags의 4 = 설치 완료, 2 = 업데이트 필요
        public var isFullyInstalled: Bool { stateFlags & 4 != 0 && stateFlags & 2 == 0 }
    }

    static func manifestURL(in dir: URL, appid: Int) -> URL {
        dir.appendingPathComponent("steamapps/appmanifest_\(appid).acf")
    }

    public static func manifest(in dir: URL, appid: Int) -> AppManifest? {
        guard let data = try? Data(contentsOf: manifestURL(in: dir, appid: appid)) else { return nil }
        return parseManifest(String(decoding: data, as: UTF8.self), appid: appid)
    }

    /// ACF(KeyValues) 최상위의 "키" "값" 줄만 읽는다
    static func parseManifest(_ text: String, appid: Int) -> AppManifest? {
        var values: [String: String] = [:]
        var depth = 0
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "{" { depth += 1; continue }
            if trimmed == "}" { depth -= 1; continue }
            guard depth == 1 else { continue }
            let parts = trimmed.split(separator: "\"", omittingEmptySubsequences: false)
            // "key"<tab><tab>"value" → ["", key, "\t\t", value, ""]
            if parts.count >= 5 { values[String(parts[1])] = String(parts[3]) }
        }
        guard let flags = values["StateFlags"].flatMap(Int.init) else { return nil }
        if let id = values["appid"].flatMap(Int.init), id != appid { return nil }
        return AppManifest(appid: appid, name: values["name"], stateFlags: flags, buildID: values["buildid"], installDir: values["installdir"])
    }

    // MARK: 게임 등록

    public enum Registration: Equatable, Sendable {
        /// 이 폴더의 exe로 이미 등록된 게임이 있다 (업데이트)
        case existing(GameProfile)
        case added(GameProfile)
        case noExecutable
        /// exe 후보가 비슷해 고르지 못했다 (게임 폴더 기준 경로)
        case ambiguous([String])
    }

    /// 받은 폴더의 exe를 골라 게임으로 등록한다. id가 nil이면 제목·폴더 이름에서 만든다
    public func register(dir: URL, title: String, bottle: String, id: String?, appid: Int) throws -> Registration {
        let games = GameStore(paths: paths)
        let profiles = try games.all()
        let home = paths.userHome.path
        // steamcmd가 폴더 이름을 소문자로 만들기도 하고 맥 기본 볼륨은 대소문자를 구분하지 않으니 대소문자 무시로 비교한다
        let prefix = dir.standardizedFileURL.path.lowercased() + "/"
        if let existing = profiles.first(where: { HomePath.expand($0.exe, home: home).lowercased().hasPrefix(prefix) }) {
            return .existing(existing)
        }
        let candidates = ExeFinder.candidates(in: dir, title: title)
        guard !candidates.isEmpty else { return .noExecutable }
        if ExeFinder.isAmbiguous(candidates) { return .ambiguous(candidates.prefix(5).map(\.relativePath)) }
        let gameID: String
        if let id {
            try Identifier.validate(id, kind: "게임")
            gameID = id
        } else {
            gameID = Identifier.unique(from: [title, dir.lastPathComponent], fallback: "steam-\(appid)", taken: Set(profiles.map(\.id)))
        }
        let exe = dir.appendingPathComponent(candidates[0].relativePath).path
        let launcher: GameLauncher = NWJSApp.appDirectory(forExe: exe) != nil ? .nwjs : .wine
        let profile = GameProfile(id: gameID, title: title, bottle: bottle, exe: exe, launcher: launcher)
        try games.add(profile)
        return .added(try games.get(gameID))
    }
}
