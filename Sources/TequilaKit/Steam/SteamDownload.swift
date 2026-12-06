import Darwin
import Foundation

/// 받기 전에 정한 것: 상점 정보와 받을 폴더 (CLI `steam get`과 GUI가 같이 쓴다)
public struct SteamDownloadPlan: Equatable, Sendable {
    public var appid: Int
    public var info: SteamCMD.StoreInfo?
    public var target: URL
    /// 이미 받은 적 있는 폴더라 업데이트가 된다
    public var isUpdate: Bool

    public var displayName: String { info?.name ?? "앱 \(appid)" }
}

/// steamcmd의 `Update state (0x61) downloading, progress: 12.34 (123 / 456)` 한 줄
public struct SteamProgress: Equatable, Sendable {
    public var state: String
    public var fraction: Double
    public var received: Int64
    public var total: Int64

    /// 사람이 읽을 상태 이름
    public var stateText: String {
        switch state {
        case "downloading": return "받는 중"
        case "verifying install", "verifying update": return "파일 검사 중"
        case "preallocating": return "공간 확보 중"
        case "committing": return "설치 마무리 중"
        case "reconfiguring": return "준비 중"
        default: return state
        }
    }
}

/// 백그라운드 실행(`runLogged`) 결과
public enum SteamRunResult: Equatable, Sendable {
    case exited(Int32)
    /// 로그인 정보가 없거나 만료돼 비밀번호·Steam Guard를 물었다. 사용자가 터미널에서 직접 로그인해야 한다
    case needsLogin(String)
    case cancelled
}

/// 다른 스레드에서 받기를 멈추게 하는 표시
public final class SteamCancel: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false

    public init() {}

    public func cancel() {
        lock.lock(); flag = true; lock.unlock()
    }

    public var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return flag
    }
}

extension SteamCMD {
    /// 상점 정보를 읽고 받을 폴더를 정한다. dir이 없으면 이미 받은 폴더, 그것도 없으면 ~/games/steam/<제목>
    public func plan(appid: Int, dir: URL? = nil) throws -> SteamDownloadPlan {
        guard appid > 0 else { throw TequilaError.user("appid가 올바르지 않습니다: \(appid)") }
        let info = storeInfo(appid: appid)
        let titled = libraryDir.appendingPathComponent(Self.folderName(info?.name ?? "", appid: appid), isDirectory: true)
        var target = dir ?? installedDirectory(appid: appid) ?? titled
        // steamcmd가 소문자로 바꿔 둔 폴더면 제목 대소문자로 받게 한다 (끝나면 finishDownload가 이름을 되돌린다)
        if dir == nil, info != nil, target != titled,
           target.lastPathComponent.lowercased() == titled.lastPathComponent.lowercased() {
            target = titled
        }
        let steamapps = target.appendingPathComponent("steamapps")
        if FileOps.isDirectory(steamapps), Self.manifest(in: target, appid: appid) == nil,
           let others = try? FileManager.default.contentsOfDirectory(atPath: steamapps.path),
           others.contains(where: { $0.hasPrefix("appmanifest_") }) {
            let shown = HomePath.abbreviate(target.path, home: paths.userHome.path)
            throw TequilaError.user("다른 게임이 받아진 폴더입니다: \(shown) — 다른 폴더를 고르세요")
        }
        return SteamDownloadPlan(appid: appid, info: info, target: target, isUpdate: Self.manifest(in: target, appid: appid) != nil)
    }

    /// steamcmd가 끝난 뒤: 소문자로 바뀐 폴더 이름을 되돌리고 manifest를 읽는다. 설치가 끝나지 않았으면 manifest는 nil
    public func finishDownload(_ plan: SteamDownloadPlan) -> (dir: URL, manifest: AppManifest?) {
        let dir = Self.restoreFolderCase(plan.target)
        let manifest = Self.manifest(in: dir, appid: plan.appid)
        return (dir, manifest?.isFullyInstalled == true ? manifest : nil)
    }

    /// 터미널 없이 steamcmd를 돌린다 (GUI). 출력은 log 파일에 쓰고 한 줄씩 onLine으로 넘긴다.
    /// stdin은 /dev/null이라 저장된 로그인 정보로만 된다. 비밀번호·Steam Guard를 물으면 바로 끝내고 `.needsLogin`
    public func runLogged(
        _ arguments: [String], log: URL, cancel: SteamCancel? = nil, pollInterval: TimeInterval = 0.25,
        onLine: @escaping @Sendable (String) -> Void
    ) throws -> SteamRunResult {
        guard isInstalled else { throw TequilaError.user("steamcmd가 없습니다") }
        try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: log.path, contents: nil)
        // 새 세션으로 띄워 steamcmd.sh가 띄운 steamcmd까지 프로세스 그룹째 끝낼 수 있게 한다
        let handle = try runner.start(ProcessRequest(
            executable: script.path, arguments: arguments, currentDirectory: paths.steamcmdDir.path,
            output: .file(log), detached: true
        ))
        let done = DispatchSemaphore(value: 0)
        let exitCode = ExitBox()
        // GCD 공용 큐는 다른 작업이 막고 있으면 늦게 돈다. 기다리기는 전용 스레드에서
        Thread.detachNewThread {
            exitCode.set(handle.wait())
            done.signal()
        }

        let reader = LineReader(url: log)
        var stopReason: SteamRunResult?
        func stop(_ reason: SteamRunResult) {
            guard stopReason == nil else { return }
            stopReason = reason
            Darwin.kill(-handle.pid, SIGTERM)
            let pid = handle.pid
            Thread.detachNewThread {
                // 3초 안에 안 끝나면 강제 종료. 이미 끝났으면 기다리던 쪽이 종료 코드를 받아 두었다
                for _ in 0..<30 {
                    if exitCode.isSet { return }
                    usleep(100_000)
                }
                Darwin.kill(-pid, SIGKILL)
            }
        }
        func drain() {
            for line in reader.readLines() {
                onLine(line)
                if let problem = Self.loginProblem(line) { stop(.needsLogin(problem)) }
            }
            // 비밀번호 프롬프트는 줄바꿈 없이 입력을 기다린다
            if let problem = Self.loginProblem(reader.pending) { stop(.needsLogin(problem)) }
        }
        while done.wait(timeout: .now() + pollInterval) == .timedOut {
            drain()
            if cancel?.isCancelled == true { stop(.cancelled) }
        }
        drain()
        if let rest = reader.flush() { onLine(rest) }
        return stopReason ?? .exited(exitCode.code)
    }

    // MARK: 출력 해석

    private static let progressPattern = try! NSRegularExpression(
        pattern: #"Update state \(0x[0-9a-fA-F]+\) ([A-Za-z ]+), progress: ([0-9.]+) \(([0-9]+) / ([0-9]+)\)"#
    )

    /// 진행 줄이면 해석한다. 진행 줄이 아니면 nil
    public static func parseProgress(_ line: String) -> SteamProgress? {
        let range = NSRange(line.startIndex..., in: line)
        guard let m = progressPattern.firstMatch(in: line, range: range), m.numberOfRanges == 5 else { return nil }
        func group(_ i: Int) -> String { Range(m.range(at: i), in: line).map { String(line[$0]) } ?? "" }
        let percent = Double(group(2)) ?? 0
        // 받을 것이 없을 때 나오는 `unknown, progress: 0.00 (0 / 0)`은 진행이 아니다
        guard let total = Int64(group(4)), total > 0 else { return nil }
        return SteamProgress(
            state: group(1).trimmingCharacters(in: .whitespaces), fraction: min(max(percent / 100, 0), 1),
            received: Int64(group(3)) ?? 0, total: total
        )
    }

    /// 사용자가 직접 로그인해야 하는 상황을 알리는 출력이면 그 설명
    public static func loginProblem(_ text: String) -> String? {
        let lower = text.lowercased()
        if lower.contains("cached credentials not found") || lower.contains("password:") {
            return "저장된 Steam 로그인 정보가 없거나 만료됐습니다"
        }
        if lower.contains("steam guard") || lower.contains("two-factor") || lower.contains("two factor") {
            return "Steam Guard 확인이 필요합니다"
        }
        if lower.contains("invalid password") || lower.contains("login failure") {
            return "Steam에 로그인하지 못했습니다"
        }
        return nil
    }

    /// 실패 원인을 보여 줄 마지막 오류 줄 (`ERROR! Failed to install app ... (No subscription)` 등)
    public static func lastError(in lines: [String]) -> String? {
        lines.last { $0.hasPrefix("ERROR") || $0.contains("FAILED") }
    }

    // MARK: 터미널 로그인

    /// 터미널에서 직접 로그인하는 스크립트 (.command). 비밀번호·Steam Guard는 사용자가 그 창에 입력한다
    public func loginScript(account: String) throws -> String {
        try Self.validateAccount(account)
        return """
        #!/bin/zsh
        cd \(Self.shellQuote(paths.steamcmdDir.path)) || exit 1
        echo "Steam 로그인 (\(account))"
        echo "password: 입력은 화면에 보이지 않습니다. 입력 소스를 영문(ABC)으로 두고 입력하세요."
        echo "Steam Guard 코드를 묻거나 휴대폰 Steam 앱에 승인 요청이 오면 처리하세요."
        echo
        ./steamcmd.sh \(Self.loginArguments(account: account).joined(separator: " "))
        echo
        echo "끝났으면 이 창을 닫고 Tequila로 돌아가 '다시 받기'를 누르세요."

        """
    }

    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// 자라는 로그 파일을 따라 읽으며 \n, \r로 나눈 줄을 돌려준다 (steamcmd는 진행 줄을 \r로 덮어쓴다)
final class LineReader {
    let url: URL
    private var offset: UInt64 = 0
    private(set) var pending = ""

    init(url: URL) { self.url = url }

    func readLines() -> [String] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: offset)) != nil, let data = try? handle.readToEnd(), !data.isEmpty else { return [] }
        offset += UInt64(data.count)
        pending += String(decoding: data, as: UTF8.self)
        var parts = pending.components(separatedBy: CharacterSet(charactersIn: "\r\n"))
        pending = parts.removeLast()
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// 줄바꿈 없이 끝난 마지막 조각
    func flush() -> String? {
        let rest = pending.trimmingCharacters(in: .whitespaces)
        pending = ""
        return rest.isEmpty ? nil : rest
    }
}

/// 기다리는 스레드가 받은 종료 코드
final class ExitBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int32?
    func set(_ code: Int32) {
        lock.lock(); value = code; lock.unlock()
    }
    var isSet: Bool {
        lock.lock(); defer { lock.unlock() }
        return value != nil
    }
    var code: Int32 {
        lock.lock(); defer { lock.unlock() }
        return value ?? -1
    }
}

final class LockedValue<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func get() -> T {
        lock.lock(); defer { lock.unlock() }
        return value
    }
    func set(_ newValue: T) {
        lock.lock(); value = newValue; lock.unlock()
    }
}
