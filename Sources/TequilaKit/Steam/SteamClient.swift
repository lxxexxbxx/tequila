import Foundation

/// 보틀 안 윈도우용 Steam 클라이언트의 상태.
///
/// SteamAPI를 쓰는 게임(Ready or Not 등)은 Steam이 로그인을 끝낸 뒤(`SetLoginState: Success`)에 켜야
/// `connect to global user failed` 없이 붙는다. 그 전에 켜면 게임이 곧바로 끝난다.
public struct SteamClient: Sendable {
    public let bottle: String
    let paths: Paths
    let runner: any ProcessRunner

    public init(bottle: String, paths: Paths, runner: any ProcessRunner) {
        self.bottle = bottle
        self.paths = paths
        self.runner = runner
    }

    public static let windowsExe = #"C:\Program Files (x86)\Steam\steam.exe"#
    /// 창 없이 켠다: 로그인이 저장돼 있으면 메인 창을 띄우지 않고 트레이로만 켠다. 로그인이 필요하면 로그인 창은 뜬다
    public static let silentArgument = "-silent"
    /// 등록된 Steam 프로필이 없을 때 쓰는 인자 (Wine에서 CEF가 GPU·샌드박스 없이 돌게, 창 없이)
    public static let defaultArguments = ["-cef-disable-gpu", "-cef-disable-gpu-compositing", "-no-cef-sandbox", silentArgument]

    public static func isSilent(_ profile: GameProfile) -> Bool { profile.hasArgument(silentArgument) }

    public var directory: URL {
        paths.prefixDir(bottle).appendingPathComponent("drive_c/Program Files (x86)/Steam", isDirectory: true)
    }

    var exe: URL { directory.appendingPathComponent("steam.exe") }
    var loginLog: URL { directory.appendingPathComponent("logs/steamui_login.txt") }

    public var isInstalled: Bool { FileOps.exists(exe) }

    public enum Status: Equatable, Sendable {
        /// 이 보틀에 Steam이 없다
        case notInstalled
        case notRunning
        /// 켜져 있지만 로그인이 끝나지 않았다. 값은 Steam의 로그인 상태 이름 (아직 모르면 nil)
        case loggingIn(String?)
        case ready

        public var description: String {
            switch self {
            case .notInstalled: return "이 보틀에 Steam이 없습니다"
            case .notRunning: return "Steam이 꺼져 있습니다"
            case .ready: return "Steam 로그인 완료"
            case .loggingIn(let state):
                switch state {
                case "WaitingForCredentials": return "Steam 로그인을 기다리는 중 (Steam 창에서 계정을 고르거나 로그인하세요)"
                case "WaitingForNetwork", "WaitingForServerResponse": return "Steam 서버에 연결하는 중"
                case "WaitingForLibraryReady": return "Steam 사용자 데이터를 불러오는 중"
                case let other?: return "Steam 로그인 중 (\(other))"
                case nil: return "Steam이 시작하는 중"
                }
            }
        }
    }

    /// 지금 상태. `since`를 주면 그 뒤에 시작한 Steam 세션의 로그만 본다 (막 켠 Steam이 지난 세션의 Success로 보이지 않게)
    public func status(since: Date? = nil) -> Status {
        guard isInstalled else { return .notInstalled }
        guard isRunning() else { return .notRunning }
        guard let text = Self.tail(of: loginLog) else { return .loggingIn(nil) }
        switch Self.loginState(in: text, since: since) {
        case "Success": return .ready
        case let state: return .loggingIn(state)
        }
    }

    /// 이 보틀의 steam.exe를 실행 파일로 올린(txt) 프로세스가 있으면 켜져 있다. 보틀마다 경로가 달라 다른 보틀의 Steam과 섞이지 않는다
    public func isRunning() -> Bool {
        guard let result = try? runner.run(ProcessRequest(
            executable: "/usr/sbin/lsof", arguments: ["-Fpf", "--", exe.path], output: .capture
        )) else { return false }
        return result.stdout.split(separator: "\n").contains("ftxt")
    }

    /// 마지막 Steam 세션(`Client version:` 줄부터)에서 마지막으로 바뀐 로그인 상태
    static func loginState(in text: String, since: Date? = nil) -> String? {
        // Steam 로그는 \r\n — Swift에서는 "\r\n"이 한 글자라 "\n"으로 나누면 안 나뉜다
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard let start = lines.lastIndex(where: { $0.contains("] Client version:") }) else { return nil }
        if let since, let started = timestamp(lines[start]), started < since.addingTimeInterval(-2) { return nil }
        let marker = "SetLoginState: "
        for line in lines[start...].reversed() {
            guard let range = line.range(of: marker) else { continue }
            return line[range.upperBound...].split(separator: " ").first.map(String.init)
        }
        return nil
    }

    /// `[2026-12-07 23:16:31] ...` 줄의 시각 (Steam은 로컬 시각으로 쓴다)
    static func timestamp(_ line: String) -> Date? {
        guard line.hasPrefix("["), line.count > 20 else { return nil }
        let text = String(line.dropFirst().prefix(19))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: text)
    }

    var bootstrapLog: URL { directory.appendingPathComponent("logs/bootstrap_log.txt") }

    /// Steam이 스스로 업데이트하는 단계. 처음 설치한 Steam은 본체(수백 MB)를 받는 동안 CEF 창을 띄우지 않는다
    public struct Update: Equatable, Sendable {
        /// Steam이 쓴 그대로의 단계 (Steam 언어로). 진행률 괄호는 뺀다
        public let message: String
        public let fraction: Double?
    }

    /// `bootstrap_log.txt`가 `within`초 안에 바뀌었으면 마지막 줄의 단계. 업데이트가 끝나 조용해지면 nil
    public func update(within: TimeInterval = 30, now: Date = Date()) -> Update? {
        guard let modified = (try? FileManager.default.attributesOfItem(atPath: bootstrapLog.path))?[.modificationDate] as? Date,
              now.timeIntervalSince(modified) < within,
              let text = Self.tail(of: bootstrapLog, bytes: 4096) else { return nil }
        return Self.update(fromLog: text)
    }

    /// `[2026-12-19 16:56:04] 업데이트 다운로드 중...(141,793/336,229KB)` 또는
    /// `[...] Downloading update (141,793 of 336,229 KB)...` 같은 마지막 줄
    static func update(fromLog text: String) -> Update? {
        guard var line = text.split(whereSeparator: \.isNewline).last(where: { !$0.allSatisfy(\.isWhitespace) }).map(String.init)
        else { return nil }
        if line.hasPrefix("["), let close = line.firstIndex(of: "]") {
            line = String(line[line.index(after: close)...])
        }
        var fraction: Double?
        let progress = /\(\s*([\d,]+)\s*(?:\/|of)\s*([\d,]+)\s*KB\s*\)/
        if let match = line.firstMatch(of: progress),
           let done = Double(match.1.replacing(",", with: "")),
           let total = Double(match.2.replacing(",", with: "")), total > 0 {
            fraction = min(done / total, 1)
            line.removeSubrange(match.range)
        }
        let message = line.trimmingCharacters(in: .whitespaces)
        guard !message.isEmpty else { return nil }
        return Update(message: message, fraction: fraction)
    }

    /// 큰 로그도 끝 64KB만 읽는다
    static func tail(of url: URL, bytes: UInt64 = 65_536) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: size > bytes ? size - bytes : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// 로그인이 끝날 때까지 기다린다. 끝나면 `.ready`, 시간이 지나거나 취소되거나 Steam이 꺼지면 그때의 상태.
    /// `startedAt`은 방금 Steam을 켰을 때: 그 뒤 세션만 보고, 프로세스가 뜨기 전 `startupGrace` 동안은 꺼져 있어도 기다린다.
    /// 켜져 있던 Steam이 꺼져도 `startupGrace` 동안은 기다린다 (Steam 창 보기를 켜려고 Steam을 다시 켤 때).
    /// `reported`는 이미 알린 상태 (같은 상태를 두 번 알리지 않게)
    public func waitUntilReady(
        timeout: TimeInterval = 300, pollInterval: TimeInterval = 2, startedAt: Date? = nil, startupGrace: TimeInterval = 60,
        cancel: SteamCancel? = nil, reported: Status? = nil, onChange: (Status) -> Void = { _ in }
    ) -> Status {
        let deadline = Date().addingTimeInterval(timeout)
        var last = reported
        var lastAlive = startedAt
        while true {
            let current = status(since: startedAt)
            if current != last { onChange(current); last = current }
            switch current {
            case .ready, .notInstalled: return current
            case .notRunning:
                guard let lastAlive, Date().timeIntervalSince(lastAlive) < startupGrace else { return current }
            case .loggingIn: lastAlive = Date()
            }
            if cancel?.isCancelled == true || Date() >= deadline { return current }
            Thread.sleep(forTimeInterval: pollInterval)
        }
    }

    /// 게임을 켜기 전에: Steam이 꺼져 있으면 `start`로 켜고, 로그인이 끝날 때까지 기다린다.
    /// 준비되면(또는 보틀에 Steam이 없으면) 그냥 돌아오고, 못 기다리면 이유를 담은 오류를 던진다. 취소되면 `false`
    @discardableResult
    public func prepare(
        among games: [GameProfile], timeout: TimeInterval = 300, pollInterval: TimeInterval = 2, cancel: SteamCancel? = nil,
        start: (GameProfile) throws -> Void, onChange: (Status) -> Void = { _ in }
    ) throws -> Bool {
        var startedAt: Date?
        switch status() {
        case .ready, .notInstalled: return true
        case .loggingIn: break
        case .notRunning:
            let profile = launchProfile(among: games)
            onChange(.notRunning)
            try start(profile)
            startedAt = Date()
        }
        let result = waitUntilReady(
            timeout: timeout, pollInterval: pollInterval, startedAt: startedAt, cancel: cancel,
            reported: startedAt == nil ? nil : .notRunning, onChange: onChange
        )
        switch result {
        case .ready, .notInstalled: return true
        case _ where cancel?.isCancelled == true: return false
        case .notRunning: throw TequilaError.user("Steam이 꺼졌습니다. Steam을 다시 켜고 로그인한 뒤 실행하세요")
        case .loggingIn:
            throw TequilaError.user(
                "Steam 로그인이 \(Int(timeout / 60))분 안에 끝나지 않았습니다 (\(result.description)). 로그인을 마친 뒤 다시 실행하세요"
            )
        }
    }

    /// Steam에 정상 종료를 요청할 때 실행할 프로필 (`steam.exe -shutdown`). 켜진 Steam이 받아 스스로 끝난다
    public func shutdownProfile(among games: [GameProfile]) -> GameProfile {
        var profile = launchProfile(among: games)
        profile.id = "\(profile.id)-shutdown"
        profile.args = ["-shutdown"]
        return profile
    }

    /// 켜져 있는 Steam의 메인 창을 열 때 실행할 프로필 (`steam.exe steam://open/main`). 켜진 Steam이 받아 창을 연다
    public func openMainProfile(among games: [GameProfile]) -> GameProfile {
        openURLProfile("steam://open/main", among: games)
    }

    /// 켜져 있는 Steam에 `steam://` 주소를 넘기는 실행 (`steam://open/games`, `steam://rungameid/<appid>` 등).
    /// Steam이 꺼져 있으면 그 주소로 Steam이 켜진다
    public func openURLProfile(_ url: String, among games: [GameProfile]) -> GameProfile {
        var profile = launchProfile(among: games)
        let suffix = url.replacingOccurrences(of: "steam://", with: "").split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "-")
        profile.id = "\(profile.id)-\(suffix)"
        profile.args = [url]
        return profile
    }

    /// Steam 프로세스가 사라질 때까지 기다린다. 사라졌으면 true
    public func waitUntilStopped(timeout: TimeInterval = 60, pollInterval: TimeInterval = 1) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while isRunning() {
            if Date() >= deadline { return false }
            Thread.sleep(forTimeInterval: pollInterval)
        }
        return true
    }

    /// Steam을 켤 때 쓸 프로필: 이 보틀에 등록된 steam.exe 프로필, 없으면 기본 인자로 만든 임시 프로필
    public func launchProfile(among games: [GameProfile]) -> GameProfile {
        games.first { $0.bottle == bottle && Self.isSteamExe($0.exe) }
            ?? GameProfile(id: "steam", title: "Steam (Windows)", bottle: bottle, exe: Self.windowsExe, args: Self.defaultArguments)
    }

    public static func isSteamExe(_ exe: String) -> Bool {
        exe.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last?.lowercased() == "steam.exe"
    }

    /// Steam 클라이언트가 켜져 있어야 하는 게임인가: Wine으로 실행하고, 보틀에 Steam이 있고,
    /// 게임 폴더(또는 위 폴더)에 `steamapps/appmanifest_*.acf`가 있거나 exe 옆에 `steam_appid.txt`가 있다
    public static func needsClient(_ game: GameProfile, paths: Paths) -> Bool {
        guard game.launcher == .wine, !isSteamExe(game.exe) else { return false }
        let steamExe = paths.prefixDir(game.bottle).appendingPathComponent("drive_c/Program Files (x86)/Steam/steam.exe")
        guard FileOps.exists(steamExe) else { return false }
        guard let exe = macPath(game.exe, bottle: game.bottle, paths: paths) else { return false }
        var dir = exe.deletingLastPathComponent()
        if FileOps.exists(dir.appendingPathComponent("steam_appid.txt")) { return true }
        for _ in 0..<6 {
            let steamapps = dir.appendingPathComponent("steamapps")
            if let names = try? FileManager.default.contentsOfDirectory(atPath: steamapps.path),
               names.contains(where: { $0.hasPrefix("appmanifest_") && $0.hasSuffix(".acf") }) {
                return true
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path || dir.path == paths.userHome.path { break }
            dir = parent
        }
        return false
    }

    /// 게임 프로필의 exe를 맥 경로로 (`C:\...`는 보틀의 drive_c 아래)
    static func macPath(_ exe: String, bottle: String, paths: Paths) -> URL? {
        if ExecutableTarget.isWindowsPath(exe) {
            guard exe.lowercased().hasPrefix(#"c:\"#) else { return nil }
            let rest = exe.dropFirst(3).replacingOccurrences(of: "\\", with: "/")
            return paths.prefixDir(bottle).appendingPathComponent("drive_c").appendingPathComponent(rest)
        }
        return URL(fileURLWithPath: HomePath.expand(exe, home: paths.userHome.path))
    }
}
