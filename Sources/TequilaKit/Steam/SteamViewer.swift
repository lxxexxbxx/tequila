import Foundation

/// 보틀 안 윈도우용 Steam의 창 보기.
///
/// Wine에서 Steam 창(CEF)은 검게만 나온다. Steam을 `-cef-enable-debugging`으로 켜면 CEF가 127.0.0.1:8080에
/// Chrome 원격 디버깅(CDP)을 열고, 그 페이지의 화면을 받아 보여 주고 클릭·글자를 보낼 수 있다.
/// 이 포트에는 인증이 없어 이 맥의 다른 프로그램도 로그인된 Steam을 조작할 수 있으므로, 사용자가 켤 때만 쓴다
public enum SteamViewer {
    public static let argument = "-cef-enable-debugging"
    public static let port = 8080
    static let base = URL(string: "http://127.0.0.1:\(port)")!

    /// Steam 프로필이 창 보기를 켠 채로 Steam을 켜는가
    public static func isEnabled(_ profile: GameProfile) -> Bool { profile.hasArgument(argument) }

    /// Steam 폴더에 이 파일이 있으면 인자 없이도 Steam이 늘 디버깅 포트를 연다
    public static let flagFileName = ".cef-enable-remote-debugging"

    public static func flagFile(in steamDirectory: URL) -> URL {
        steamDirectory.appendingPathComponent(flagFileName)
    }

    /// 다음에 Steam을 켤 때 디버깅 포트가 열리는가: 프로필 인자나 Steam 폴더의 플래그 파일
    public static func isEnabled(_ profile: GameProfile, steamDirectory: URL) -> Bool {
        isEnabled(profile) || FileOps.exists(flagFile(in: steamDirectory))
    }

    /// 창 보기를 끌 때 플래그 파일도 휴지통으로 옮긴다. 옮겼으면 true
    @discardableResult
    public static func removeFlagFile(in steamDirectory: URL) throws -> Bool {
        let flag = flagFile(in: steamDirectory)
        guard FileOps.exists(flag) else { return false }
        _ = try FileOps.trash(flag)
        return true
    }

    /// 창 보기 인자를 더하거나 뺀 프로필
    public static func setEnabled(_ enabled: Bool, on profile: GameProfile) -> GameProfile {
        profile.settingArgument(argument, enabled)
    }

    /// CEF가 창이 다른 창에 가려졌다고 보고 그리기를 멈추지 않게 한다. 게임 창(전체 화면)이 Wine 안에서 Steam 창을 덮으면
    /// Steam 화면이 멈춰 Windows 화면에서 Steam 창이 사라지고, 앞으로 불러도 다시 그리지 않았다
    public static let disableOcclusionArgument = "-cef-disable-occlusion"

    /// Steam을 켤 때 넘길 인자: 창 보기를 켠 Steam이면 가림 감지를 끄는 인자를 더한다 (이미 있으면 그대로)
    public static func launchArguments(for profile: GameProfile) -> [String] {
        guard SteamClient.isSteamExe(profile.exe), isEnabled(profile),
              !profile.hasArgument(disableOcclusionArgument) else { return profile.args }
        return profile.args + [disableOcclusionArgument]
    }

    /// CEF가 알려 주는 디버깅 대상 하나
    public struct Page: Decodable, Equatable, Sendable, Identifiable {
        public var id: String
        public var type: String
        public var title: String
        public var url: String
        public var webSocketDebuggerUrl: String?

        public init(id: String, type: String, title: String, url: String, webSocketDebuggerUrl: String? = nil) {
            self.id = id
            self.type = type
            self.title = title
            self.url = url
            self.webSocketDebuggerUrl = webSocketDebuggerUrl
        }

        /// 웹소켓 주소 (CEF는 localhost로 알려 주지만 IPv6로 가지 않게 127.0.0.1로)
        public var socketURL: URL? {
            webSocketDebuggerUrl.flatMap { URL(string: $0.replacingOccurrences(of: "ws://localhost:", with: "ws://127.0.0.1:")) }
        }
    }

    /// 보여 줄 만한 페이지: 화면이 있는 page이고 Steam의 공용 스크립트 컨텍스트가 아닌 것. 메인 Steam 창을 앞에.
    /// 메뉴·Supernav(마우스를 올릴 때 뜨는 팝업)와 빈 `data:` 페이지는 평소 숨어 있어 뺀다.
    /// 게임 안 오버레이(게임을 켜면 생기는 `SP Overlay`·오버레이 친구 목록 등)와 아직 주소가 없는 페이지도 뺀다
    public static func viewable(_ pages: [Page]) -> [Page] {
        let list = pages.filter { page in
            page.type == "page" && page.socketURL != nil && !page.title.contains("SharedJSContext")
                && !page.title.hasSuffix("Menu") && !page.title.hasSuffix("Supernav") && !page.title.hasPrefix("data:")
                && !page.url.isEmpty && !isGameOverlay(url: page.url)
        }
        return list.filter { $0.title == "Steam" } + list.filter { $0.title != "Steam" }
    }

    /// 게임 안에 그리는 Steam 오버레이 페이지인가: Steam이 만든 창 주소의 `pid`가 게임 프로세스다 (Steam 자신의 창은 `pid=0`)
    public static func isGameOverlay(url: String) -> Bool {
        guard url.hasPrefix("about:blank?"), let match = url.firstMatch(of: /[?&]pid=(\d+)/), let pid = Int(match.1) else { return false }
        return pid != 0
    }

    /// 8080 포트의 주인이 Steam인가 (다른 개발 서버일 수 있다)
    public static func looksLikeSteam(_ pages: [Page]) -> Bool {
        pages.contains { $0.url.contains("steamloopback.host") || $0.title.contains("SharedJSContext") }
    }

    /// 디버깅 포트의 페이지 목록. 포트가 닫혀 있으면 nil, 포트 주인이 Steam이 아니면 오류
    public static func pages(timeout: TimeInterval = 2) async throws -> [Page]? {
        var request = URLRequest(url: base.appendingPathComponent("json/list"))
        request.timeoutInterval = timeout
        let data: Data
        do {
            (data, _) = try await URLSession.shared.data(for: request)
        } catch {
            return nil
        }
        guard let pages = try? JSONDecoder().decode([Page].self, from: data) else {
            throw TequilaError.environment("127.0.0.1:\(port)에 Steam이 아닌 프로그램이 있습니다. 그 프로그램을 끄고 다시 시도하세요")
        }
        guard looksLikeSteam(pages) else {
            throw TequilaError.environment("127.0.0.1:\(port)의 디버깅 대상이 Steam이 아닙니다. 그 프로그램을 끄고 다시 시도하세요")
        }
        return pages
    }

    /// 글자 대신 보낼 수 있는 키 (CDP의 windowsVirtualKeyCode와 key 이름)
    public enum Key: String, CaseIterable, Sendable {
        case tab = "Tab", enter = "Enter", backspace = "Backspace", escape = "Escape"
        case left = "ArrowLeft", right = "ArrowRight", up = "ArrowUp", down = "ArrowDown"

        var code: Int {
            switch self {
            case .tab: return 9
            case .enter: return 13
            case .backspace: return 8
            case .escape: return 27
            case .left: return 37
            case .up: return 38
            case .right: return 39
            case .down: return 40
            }
        }
    }
}

/// CEF 페이지 하나와의 CDP 연결 (웹소켓). 응답은 id로 짝지어 돌려주고, id 없는 알림(이벤트)은 `events`로 흘려보낸다
public actor CDPSession {
    public let url: URL
    private let task: URLSessionWebSocketTask
    private var nextID = 0
    private var pending: [Int: CheckedContinuation<Data, Error>] = [:]
    private var failure: Error?

    /// CDP 이벤트 하나 (`Page.screencastFrame` 등). `params`는 JSON 원문
    public struct Event: Sendable {
        public let method: String
        public let params: Data
    }

    /// CDP 이벤트. 연결이 끊기면 끝난다. 한 곳에서만 읽는다
    public nonisolated let events: AsyncStream<Event>
    private let eventSink: AsyncStream<Event>.Continuation

    public init(url: URL) {
        self.url = url
        task = URLSession.shared.webSocketTask(with: url)
        // CEF 화면 캡처(PNG base64)는 기본 한도 1 MB를 넘는다
        task.maximumMessageSize = 64 * 1024 * 1024
        task.resume()
        // 화면 프레임은 밀리면 최신 것만 의미가 있다
        (events, eventSink) = AsyncStream.makeStream(of: Event.self, bufferingPolicy: .bufferingNewest(64))
        Task { await self.receiveLoop() }
    }

    public var isClosed: Bool { failure != nil }

    public func close() {
        task.cancel(with: .goingAway, reason: nil)
        fail(TequilaError.environment("Steam 창 연결을 닫았습니다"))
    }

    private func receiveLoop() async {
        while failure == nil {
            do {
                let message = try await task.receive()
                let data: Data
                switch message {
                case .data(let d): data = d
                case .string(let s): data = Data(s.utf8)
                @unknown default: continue
                }
                guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                if object["id"] == nil, let method = object["method"] as? String {
                    let params = (object["params"]).flatMap { try? JSONSerialization.data(withJSONObject: $0) } ?? Data("{}".utf8)
                    eventSink.yield(Event(method: method, params: params))
                    continue
                }
                guard let id = object["id"] as? Int,
                      let continuation = pending.removeValue(forKey: id) else { continue }
                if let error = object["error"] as? [String: Any] {
                    continuation.resume(throwing: TequilaError.environment("Steam 창 요청 실패: \(error["message"] as? String ?? "\(error)")"))
                } else {
                    continuation.resume(returning: data)
                }
            } catch {
                fail(error)
            }
        }
    }

    private func fail(_ error: Error) {
        if failure == nil { failure = error }
        eventSink.finish()
        let waiting = pending
        pending = [:]
        for continuation in waiting.values { continuation.resume(throwing: error) }
    }

    /// 응답이 오지 않은 요청. 연결은 살아 있다 (예: 닫히거나 숨은 Steam 창은 화면 캡처에 답하지 않는다)
    public struct Timeout: Error, Sendable {
        public let method: String
    }

    /// 요청을 보내고 응답 JSON(원문)을 받는다. `params`는 JSON으로 바꿀 수 있는 값.
    /// `timeout` 안에 답이 없으면 `Timeout`을 던진다 (늦게 온 답은 버린다)
    func call(_ method: String, _ params: [String: any Sendable] = [:], timeout: Duration = .seconds(10)) async throws -> Data {
        if let failure { throw failure }
        nextID += 1
        let id = nextID
        let body = try JSONSerialization.data(withJSONObject: ["id": id, "method": method, "params": params] as [String: Any])
        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            task.send(.string(String(decoding: body, as: UTF8.self))) { error in
                if let error { Task { await self.failRequest(id, error) } }
            }
            Task {
                try? await Task.sleep(for: timeout)
                self.failRequest(id, Timeout(method: method))
            }
        }
    }

    /// 답을 기다리지 않고 보낸다 (마우스 이동처럼 잦고 순서만 지키면 되는 입력). 답은 받는 쪽에서 버린다.
    /// 한 actor 안에서 부른 순서대로 나간다
    public func fire(_ method: String, _ params: [String: any Sendable] = [:]) {
        guard failure == nil else { return }
        nextID += 1
        guard let body = try? JSONSerialization.data(withJSONObject: ["id": nextID, "method": method, "params": params] as [String: Any]) else { return }
        task.send(.string(String(decoding: body, as: UTF8.self))) { error in
            if let error { Task { await self.fail(error) } }
        }
    }

    private func failRequest(_ id: Int, _ error: Error) {
        pending.removeValue(forKey: id)?.resume(throwing: error)
    }

    /// 지금 화면 (PNG)
    public func screenshot() async throws -> Data {
        let data = try await call("Page.captureScreenshot", ["format": "png"], timeout: .seconds(5))
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = object["result"] as? [String: Any],
              let base64 = result["data"] as? String,
              let png = Data(base64Encoded: base64) else {
            throw TequilaError.environment("Steam 창 화면을 읽지 못했습니다")
        }
        return png
    }

    /// 화면 좌표(픽셀)를 왼쪽 클릭
    public func click(x: Double, y: Double) async throws {
        for type in ["mousePressed", "mouseReleased"] {
            _ = try await call("Input.dispatchMouseEvent", ["type": type, "x": x, "y": y, "button": "left", "clickCount": 1])
        }
    }

    /// 마우스 휠 (deltaY > 0이면 아래로)
    public func scroll(x: Double, y: Double, deltaY: Double) async throws {
        _ = try await call("Input.dispatchMouseEvent", ["type": "mouseWheel", "x": x, "y": y, "deltaX": 0, "deltaY": deltaY])
    }

    /// 지금 칸에 글자를 넣는다 (입력한 글자는 어디에도 남기지 않는다)
    public func insertText(_ text: String) async throws {
        _ = try await call("Input.insertText", ["text": text])
    }

    public func press(_ key: SteamViewer.Key) async throws {
        for type in ["rawKeyDown", "keyUp"] {
            _ = try await call("Input.dispatchKeyEvent", [
                "type": type, "windowsVirtualKeyCode": key.code, "key": key.rawValue, "code": key.rawValue,
            ])
        }
        if key == .enter {
            _ = try await call("Input.dispatchKeyEvent", ["type": "char", "text": "\r"])
        }
    }
}
