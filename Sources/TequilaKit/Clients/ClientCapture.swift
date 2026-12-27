import Foundation

/// Windows 화면 안에 띄우는 클라이언트형 런처 (STOVE 등). Steam은 CEF 디버깅 포트로 따로 다룬다 (`SteamViewer`).
///
/// 새 클라이언트는 `known`에 하나 더하면 된다: 설치된 실행 파일 자리, 그 클라이언트의 프로세스를 알아볼 경로 조각, 설치하는 방법.
/// 클라이언트가 켜는 게임은 경로가 달라 건드리지 않고 보통 맥 창으로 뜬다
public struct ClientApp: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    /// 설치된 실행 파일 (Windows 경로)
    public let exe: String
    /// 이 클라이언트의 프로세스(런처, 도우미, CEF)만 명령 줄에 가진 경로 조각. 게임 폴더와 겹치면 안 된다
    public let processPaths: [String]
    /// 켤 때 넘길 인자
    public let args: [String]
    /// 앱에서 설치할 수 있으면 그 방법 (`ClientInstaller`)
    public let setup: ClientSetup?

    public init(id: String, name: String, exe: String, processPaths: [String], args: [String] = [], setup: ClientSetup? = nil) {
        self.id = id
        self.name = name
        self.exe = exe
        self.processPaths = processPaths
        self.args = args
        self.setup = setup
    }

    /// Smilegate STOVE. 게임은 따로 고른 라이브러리 폴더에 깔리므로 `\Smilegate\STOVE\`와 겹치지 않는다
    public static let stove = ClientApp(
        id: "stove", name: "STOVE", exe: #"C:\ProgramData\Smilegate\STOVE\STOVE.exe"#,
        processPaths: [#"\Smilegate\STOVE\"#, #"\Smilegate\watchdog\"#],
        // STOVE의 화면은 CEF다. GPU 프로세스가 따로 있으면 그 프로세스가 STOVE 창에 그리는 가운데 페이지를 Wine이 보여 주지 못해 비고,
        // DXVK에 없는 CreateSwapChainForComposition 때문에 그 프로세스가 거듭 죽는다 → 한 프로세스에서 소프트웨어로 그린다
        // Chromium의 스택 표본 측정기는 멈춘 스레드의 rsp가 제 스택 안이라고 보는데 Wine에서는 아닐 때가 있어, 가끔 STOVE가 통째로 종료된다 → 끈다
        args: ["--in-process-gpu", "--disable-gpu", "--disable-gpu-compositing", "--disable-stack-profiler"],
        setup: ClientSetup(
            url: URL(string: "https://sgs-live-dl.game.playstove.com/game/lcs/STOVESetup.exe")!, fileName: "STOVESetup.exe",
            size: 69_576_248, sha256: "8601472b811706591d0bb34c402c38488db8844f8d15e3d8540ae530bfe1daa1",
            bottle: "stove", locale: "ko_KR.UTF-8",
            // 설치 도우미와 STOVE 모두 제 폴더의 MS 정품 런타임을 써야 한다 (docs/NOTES.md 2026-12-09)
            dllOverrides: ["concrt140": "n,b", "msvcp140": "n,b", "msvcp140_1": "n,b", "vcruntime140": "n,b", "vcruntime140_1": "n,b"],
            processNames: ["STOVESetup.exe", "LauncherSetup.exe"]
        )
    )

    public static let known: [ClientApp] = [.stove]

    /// 이 명령 줄(`ps`의 command, Wine 프로세스는 `C:\...\x.exe 인자…`)이 어느 클라이언트의 것인가.
    /// 실행 파일 경로만 본다. 라이브러리(nodock.m의 isGame)와 같은 규칙이다
    public static func owner(ofCommand command: String) -> ClientApp? {
        guard command.range(of: #"^[A-Za-z]:\\"#, options: .regularExpression) != nil,
              let end = command.range(of: ".exe", options: .caseInsensitive) else { return nil }
        let exe = command[..<end.upperBound]
        return known.first { client in
            client.processPaths.contains { exe.range(of: $0, options: .caseInsensitive) != nil }
        }
    }

    /// 이 보틀에 설치되어 있나
    public func isInstalled(in bottle: String, paths: Paths) -> Bool {
        FileOps.exists(ClientCapture.hostPath(exe, bottle: bottle, paths: paths))
    }

    /// 실행에 쓰는 프로필 (게임 목록에 저장하지 않는다)
    public func profile(bottle: String) -> GameProfile {
        GameProfile(id: "\(id)-client-\(bottle)", title: name, bottle: bottle, exe: exe, args: args)
    }
}

/// 클라이언트를 Windows 화면 안에 보이게 켜는 방법.
///
/// 같은 라이브러리(support/nodock/nodock.m)를 capture 방식으로 끼워 넣는다: 클라이언트의 맥 창은 바탕화면 그림 아래 층
/// (`windowLevel`)에 숨어 있고, Tequila가 그 창들의 화면을 캡처해 그리며 입력은 프로세스마다 열린 유닉스 소켓으로 보낸다
public enum ClientCapture {
    /// 라이브러리가 클라이언트 창을 두는 층 (바탕화면 그림 바로 아래). macOS의 배경화면 앱도 이 층을 쓰므로 주인 프로세스까지 봐야 한다
    public static let windowLevel = -2147483625

    /// 입력 소켓을 두는 곳: `/tmp/tequila-<uid>/<pid>.sock` (소켓 경로는 104바이트까지라 짧게)
    public static func inputDirectory(uid: uid_t = getuid()) -> URL {
        URL(fileURLWithPath: "/tmp/tequila-\(uid)", isDirectory: true)
    }

    public static func socket(pid: Int32, uid: uid_t = getuid()) -> URL {
        inputDirectory(uid: uid).appendingPathComponent("\(pid).sock")
    }

    /// 끝난 프로세스가 남긴 소켓을 치운다 (강제로 끝나면 스스로 지우지 못한다)
    public static func removeStaleSockets(in directory: URL = inputDirectory()) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasSuffix(".sock") {
            guard let pid = pid_t(name.dropLast(5)), pid > 0, kill(pid, 0) != 0, errno == ESRCH else { continue }
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    /// 이 클라이언트를 켤 때 더할 환경 변수. 라이브러리가 없으면 비어 있다 (그때는 보통 맥 창으로 뜬다)
    public static func environment(for client: ClientApp, paths: Paths) -> [String: String] {
        let library = SteamNoDock.library(paths: paths)
        guard FileOps.exists(library) else { return [:] }
        return [
            SteamNoDock.variable: library.path,
            "TEQUILA_NODOCK_MODE": "capture",
            "TEQUILA_NODOCK_ONLY": client.processPaths.joined(separator: ";"),
            "TEQUILA_INPUT_DIR": inputDirectory().path,
        ]
    }

    /// `C:\...` 를 보틀의 drive_c 아래 맥 경로로
    public static func hostPath(_ windows: String, bottle: String, paths: Paths) -> URL {
        var rest = windows
        if rest.count >= 2, rest.dropFirst().first == ":" { rest = String(rest.dropFirst(2)) }
        let relative = rest.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return paths.prefixDir(bottle).appendingPathComponent("drive_c").appendingPathComponent(relative)
    }

    // MARK: 입력 명령 (라이브러리의 소켓 한 줄)

    public enum MouseKind: String, Sendable {
        case down, up, drag, move
    }

    /// 좌표는 화면 왼쪽 위 기준 포인트, 단추는 0 왼쪽·1 오른쪽·2 가운데
    public static func mouse(window: Int, _ kind: MouseKind, x: Double, y: Double, button: Int, clicks: Int, flags: UInt) -> String {
        "mouse \(window) \(kind.rawValue) \(format(x)) \(format(y)) \(button) \(clicks) \(flags)"
    }

    public static func scroll(window: Int, x: Double, y: Double, dx: Double, dy: Double) -> String {
        "scroll \(window) \(format(x)) \(format(y)) \(format(dx)) \(format(dy))"
    }

    /// 맥 키 코드 그대로 (Wine이 영문 자판으로 읽는다)
    public static func key(window: Int, down: Bool, keyCode: UInt16, flags: UInt) -> String {
        "key \(window) \(down ? "down" : "up") \(keyCode) \(flags)"
    }

    /// 조합이 끝난 글자. 줄바꿈은 보내지 않는다 (Enter는 키로)
    public static func text(window: Int, _ text: String) -> String? {
        let clean = text.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
        return clean.isEmpty ? nil : "text \(window) \(clean)"
    }

    public static func move(window: Int, x: Double, y: Double) -> String {
        "move \(window) \(format(x)) \(format(y))"
    }

    public static func close(window: Int) -> String { "close \(window)" }
    public static func minimize(window: Int) -> String { "minimize \(window)" }
    /// 최소화한 창을 되돌린다
    public static func restore(window: Int) -> String { "restore \(window)" }

    /// 라이브러리가 최소화한 창에 매기는 층 (nodock.m의 kMinimized). 화면에서 내린 창이라 보이지는 않는다
    public static let minimizedLevel = -2147483000

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}
