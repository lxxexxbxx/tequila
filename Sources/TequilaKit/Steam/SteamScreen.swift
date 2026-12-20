import Foundation

/// Steam 창을 실시간으로 보여 주고 마우스·키보드를 그대로 보내는 데 쓰는 것들 (Windows 화면).
///
/// 화면은 `Page.startScreencast`로 바뀔 때마다 JPEG 프레임을 받는다 (PNG를 1초마다 찍던 창 보기보다 훨씬 부드럽다).
/// 입력은 `Input.dispatchMouseEvent`·`Input.dispatchKeyEvent`·`Input.insertText`로 보낸다.
public enum SteamScreen {
    // MARK: 화면

    /// `Page.screencastFrame` 이벤트 하나
    public struct Frame: Decodable, Sendable {
        public struct Metadata: Decodable, Sendable {
            /// 페이지 크기 (CSS 픽셀). 입력 좌표는 이 기준이다
            public var deviceWidth: Double
            public var deviceHeight: Double
            public var offsetTop: Double?
            public var pageScaleFactor: Double?
        }

        /// JPEG (base64)
        public var data: String
        public var metadata: Metadata
        /// 받았다고 알려야(`Page.screencastFrameAck`) 다음 프레임이 온다
        public var sessionId: Int

        public var jpeg: Data? { Data(base64Encoded: data) }
        public var cssSize: CGSize { CGSize(width: metadata.deviceWidth, height: metadata.deviceHeight) }

        public static func decode(_ event: CDPSession.Event) -> Frame? {
            guard event.method == "Page.screencastFrame" else { return nil }
            return try? JSONDecoder().decode(Frame.self, from: event.params)
        }
    }

    /// 화면(`content`, 픽셀)을 `bounds` 안에 비율을 지켜 가운데 맞춘 자리
    public static func fittedRect(content: CGSize, in bounds: CGRect) -> CGRect {
        guard content.width > 0, content.height > 0, bounds.width > 0, bounds.height > 0 else { return .zero }
        let scale = min(bounds.width / content.width, bounds.height / content.height)
        let size = CGSize(width: content.width * scale, height: content.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }

    /// 뷰 안의 점을 페이지 좌표(CSS 픽셀)로. 화면 밖이면 nil.
    /// `flipped`가 false면(AppKit 기본) y가 아래에서 위로 커지므로 뒤집는다
    public static func pagePoint(_ point: CGPoint, viewBounds: CGRect, page: CGSize, flipped: Bool) -> CGPoint? {
        let rect = fittedRect(content: page, in: viewBounds)
        guard rect.width > 0, (rect.minX...rect.maxX).contains(point.x), (rect.minY...rect.maxY).contains(point.y) else { return nil }
        let scale = page.width / rect.width
        let x = (point.x - rect.minX) * scale
        let yFromTop = flipped ? point.y - rect.minY : rect.maxY - point.y
        return CGPoint(x: x, y: yFromTop * scale)
    }

    // MARK: 입력

    /// CDP 수정키 비트: Alt=1, Ctrl=2, Meta=4, Shift=8.
    /// 맥의 ⌘는 윈도우의 Ctrl로 보낸다 (⌘C·⌘V·⌘A가 Steam에서 그대로 통하게)
    public static func modifiers(shift: Bool, control: Bool, option: Bool, command: Bool) -> Int {
        (option ? 1 : 0) | (control || command ? 2 : 0) | (shift ? 8 : 0)
    }

    public enum MouseButton: String, Sendable {
        case none, left, right, middle

        /// `buttons` 비트 (눌린 버튼)
        public var bit: Int {
            switch self {
            case .none: return 0
            case .left: return 1
            case .right: return 2
            case .middle: return 4
            }
        }
    }

    /// 윈도우 키 하나 (CDP `key`·`code`·`windowsVirtualKeyCode`)
    public struct Key: Equatable, Sendable {
        public var key: String
        public var code: String
        public var windowsCode: Int
        /// Enter처럼 글자도 함께 보내야 하는 키 (`char` 이벤트)
        public var text: String?

        public init(key: String, code: String, windowsCode: Int, text: String? = nil) {
            self.key = key
            self.code = code
            self.windowsCode = windowsCode
            self.text = text
        }
    }

    /// 글자가 아닌 키 (맥 가상 키 코드 → 윈도우 키). 여기 없는 키는 글자로 보낸다(`insertText`)
    static let specialKeys: [UInt16: Key] = [
        36: Key(key: "Enter", code: "Enter", windowsCode: 13, text: "\r"),
        76: Key(key: "Enter", code: "NumpadEnter", windowsCode: 13, text: "\r"),
        48: Key(key: "Tab", code: "Tab", windowsCode: 9),
        51: Key(key: "Backspace", code: "Backspace", windowsCode: 8),
        53: Key(key: "Escape", code: "Escape", windowsCode: 27),
        117: Key(key: "Delete", code: "Delete", windowsCode: 46),
        115: Key(key: "Home", code: "Home", windowsCode: 36),
        119: Key(key: "End", code: "End", windowsCode: 35),
        116: Key(key: "PageUp", code: "PageUp", windowsCode: 33),
        121: Key(key: "PageDown", code: "PageDown", windowsCode: 34),
        123: Key(key: "ArrowLeft", code: "ArrowLeft", windowsCode: 37),
        124: Key(key: "ArrowRight", code: "ArrowRight", windowsCode: 39),
        125: Key(key: "ArrowDown", code: "ArrowDown", windowsCode: 40),
        126: Key(key: "ArrowUp", code: "ArrowUp", windowsCode: 38),
        122: Key(key: "F1", code: "F1", windowsCode: 112),
        120: Key(key: "F2", code: "F2", windowsCode: 113),
        99: Key(key: "F3", code: "F3", windowsCode: 114),
        118: Key(key: "F4", code: "F4", windowsCode: 115),
        96: Key(key: "F5", code: "F5", windowsCode: 116),
        97: Key(key: "F6", code: "F6", windowsCode: 117),
        98: Key(key: "F7", code: "F7", windowsCode: 118),
        100: Key(key: "F8", code: "F8", windowsCode: 119),
        101: Key(key: "F9", code: "F9", windowsCode: 120),
        109: Key(key: "F10", code: "F10", windowsCode: 121),
        103: Key(key: "F11", code: "F11", windowsCode: 122),
        111: Key(key: "F12", code: "F12", windowsCode: 123),
    ]

    /// 단축키(⌘·⌃·⌥와 함께 누른 글자)용 글자·숫자 키. 맥 가상 키 코드(ANSI 배열) → 글자
    static let characterKeys: [UInt16: Character] = [
        0: "a", 11: "b", 8: "c", 2: "d", 14: "e", 3: "f", 5: "g", 4: "h", 34: "i", 38: "j", 40: "k", 37: "l", 46: "m",
        45: "n", 31: "o", 35: "p", 12: "q", 15: "r", 1: "s", 17: "t", 32: "u", 9: "v", 13: "w", 7: "x", 16: "y", 6: "z",
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 49: " ",
    ]

    /// 맥 입력기(한글 등)가 키를 글자 대신 명령으로 넘길 때(`doCommand(by:)`)의 셀렉터 → 맥 가상 키 코드와 Shift.
    /// 입력기를 거쳐야 한글 조합 중에 Enter·방향키를 눌러도 조합이 먼저 끝난다
    static let commandKeys: [String: (keyCode: UInt16, shift: Bool)] = [
        "insertNewline:": (36, false), "insertLineBreak:": (36, false), "insertNewlineIgnoringFieldEditor:": (36, false),
        "insertTab:": (48, false), "insertBacktab:": (48, true), "insertTabIgnoringFieldEditor:": (48, false),
        "deleteBackward:": (51, false), "deleteBackwardByDecomposingPreviousCharacter:": (51, false),
        "deleteForward:": (117, false), "cancelOperation:": (53, false),
        "moveLeft:": (123, false), "moveRight:": (124, false), "moveUp:": (126, false), "moveDown:": (125, false),
        "moveLeftAndModifySelection:": (123, true), "moveRightAndModifySelection:": (124, true),
        "moveUpAndModifySelection:": (126, true), "moveDownAndModifySelection:": (125, true),
        "pageUp:": (116, false), "pageDown:": (121, false), "scrollPageUp:": (116, false), "scrollPageDown:": (121, false),
        "moveToBeginningOfDocument:": (115, false), "scrollToBeginningOfDocument:": (115, false),
        "moveToEndOfDocument:": (119, false), "scrollToEndOfDocument:": (119, false),
        "moveToBeginningOfLine:": (115, false), "moveToEndOfLine:": (119, false),
    ]

    /// 입력기 명령을 윈도우 키로. 모르는 명령이면 nil
    public static func key(forCommand selector: String) -> (key: Key, shift: Bool)? {
        guard let entry = commandKeys[selector], let key = specialKeys[entry.keyCode] else { return nil }
        return (key, entry.shift)
    }

    /// 글자가 아닌 키면 그 윈도우 키
    public static func specialKey(macKeyCode: UInt16) -> Key? { specialKeys[macKeyCode] }

    /// 수정키와 함께 누른 글자 키 (Ctrl+C 등). 글자 키가 아니면 nil
    public static func shortcutKey(macKeyCode: UInt16) -> Key? {
        guard let char = characterKeys[macKeyCode] else { return nil }
        if char == " " { return Key(key: " ", code: "Space", windowsCode: 32) }
        let upper = char.uppercased()
        let code = char.isNumber ? "Digit\(char)" : "Key\(upper)"
        return Key(key: String(char), code: code, windowsCode: Int(upper.unicodeScalars.first!.value))
    }
}

extension SteamScreen {
    /// Steam이 따로 만든 창(로그인·메인·친구 창 등)은 `about:blank?createflags=…`로 시작한다. 그 밖의 페이지(상점·커뮤니티 같은
    /// 웹 페이지)는 메인 창 안에 겹쳐 놓는 BrowserView라 혼자 창이 되지 않는다
    public static func isPopupWindow(url: String) -> Bool {
        url.hasPrefix("about:blank?createflags=")
    }

    /// 겹쳐 놓인 페이지의 부모 창: `child`(화면 좌표, CSS 픽셀)를 2px 안팎으로 감싸는 창 중 가장 작은 것.
    /// 감싸는 창이 없으면 nil (따로 떠 있는 페이지)
    public static func parent(of child: CGRect, among windows: [(id: String, rect: CGRect)]) -> String? {
        guard child.width > 0, child.height > 0 else { return nil }
        let candidates = windows.filter { window in
            window.rect.insetBy(dx: -2, dy: -2).contains(child)
                && window.rect.width * window.rect.height > child.width * child.height
        }
        return candidates.min { $0.rect.width * $0.rect.height < $1.rect.width * $1.rect.height }?.id
    }

    /// `Runtime.evaluate` 결과에서 화면 위 자리 (screenX·screenY·innerWidth·innerHeight)
    static func screenRect(fromEvaluate data: Data) -> CGRect? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = (object["result"] as? [String: Any])?["result"] as? [String: Any],
              let values = result["value"] as? [Double], values.count == 4, values[2] > 0, values[3] > 0
        else { return nil }
        return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
    }
}

extension CDPSession {
    /// 화면이 바뀔 때마다 `Page.screencastFrame`을 보내 달라고 한다. 프레임마다 `ackScreencastFrame`을 해야 다음 것이 온다
    public func startScreencast(maxWidth: Int = 2560, maxHeight: Int = 1600, quality: Int = 85) async throws {
        _ = try await call("Page.startScreencast", [
            "format": "jpeg", "quality": quality, "maxWidth": maxWidth, "maxHeight": maxHeight, "everyNthFrame": 1,
        ])
    }

    public func ackScreencastFrame(_ sessionId: Int) {
        fire("Page.screencastFrameAck", ["sessionId": sessionId])
    }

    public func stopScreencast() {
        fire("Page.stopScreencast")
    }

    /// 페이지가 화면(Wine의 가상 화면) 어디에 있는지 (CSS 픽셀). 답이 없으면 nil
    public func screenRect() async -> CGRect? {
        let expression = "[screenX, screenY, innerWidth, innerHeight]"
        guard let data = try? await call("Runtime.evaluate", ["expression": expression, "returnByValue": true],
                                         timeout: .seconds(2)) else { return nil }
        return SteamScreen.screenRect(fromEvaluate: data)
    }

    /// 마우스 이벤트 하나. `type`: mouseMoved, mousePressed, mouseReleased
    public func mouse(_ type: String, x: Double, y: Double, button: SteamScreen.MouseButton, buttons: Int,
                      clickCount: Int = 0, modifiers: Int = 0) {
        fire("Input.dispatchMouseEvent", [
            "type": type, "x": x, "y": y, "button": button.rawValue, "buttons": buttons,
            "clickCount": clickCount, "modifiers": modifiers,
        ])
    }

    public func wheel(x: Double, y: Double, deltaX: Double, deltaY: Double, modifiers: Int = 0) {
        fire("Input.dispatchMouseEvent", [
            "type": "mouseWheel", "x": x, "y": y, "deltaX": deltaX, "deltaY": deltaY, "modifiers": modifiers,
        ])
    }

    /// 키 하나를 누른다(`down`) 또는 뗀다. Enter처럼 글자가 있는 키는 누를 때 `char`도 보낸다
    public func key(_ key: SteamScreen.Key, down: Bool, modifiers: Int = 0) {
        var params: [String: any Sendable] = [
            "type": down ? "rawKeyDown" : "keyUp", "key": key.key, "code": key.code,
            "windowsVirtualKeyCode": key.windowsCode, "nativeVirtualKeyCode": key.windowsCode, "modifiers": modifiers,
        ]
        fire("Input.dispatchKeyEvent", params)
        if down, let text = key.text, modifiers & ~8 == 0 {
            params["type"] = "char"
            params["text"] = text
            params["unmodifiedText"] = text
            fire("Input.dispatchKeyEvent", params)
        }
    }

    /// 확정된 글자(한글 조합이 끝난 글자 포함)를 지금 칸에 넣는다
    public func text(_ text: String) {
        fire("Input.insertText", ["text": text])
    }
}

extension SteamClient {
    /// Steam 클라이언트 자신의 프로세스(steam.exe, steamwebhelper 등). Windows 화면이 열려 있는 동안 이들의 맥 창을 숨긴다.
    /// 게임(`steamapps` 아래)과 게임 오버레이(gameoverlayui)는 빼서 게임 창은 그대로 뜬다
    public func clientProcessIDs() -> [Int32] {
        guard let result = try? runner.run(ProcessRequest(
            executable: "/bin/ps", arguments: ["-axo", "pid=,command="], output: .capture
        )) else { return [] }
        return Self.clientProcessIDs(fromPS: result.stdout)
    }

    /// `ps -axo pid=,command=` 출력에서 고른다. Wine 프로세스의 명령 줄은 윈도우 경로(`C:\...\Steam\steam.exe ...`)로 보인다
    static func clientProcessIDs(fromPS text: String) -> [Int32] {
        text.split(separator: "\n").compactMap { line in
            let line = line.drop { $0 == " " }
            guard let space = line.firstIndex(of: " "), let pid = Int32(line[..<space]) else { return nil }
            let command = line[line.index(after: space)...].lowercased()
            guard command.range(of: #"^[a-z]:\\"#, options: .regularExpression) != nil,
                  let end = command.range(of: ".exe") else { return nil }
            let exe = command[..<end.upperBound]
            let name = exe.split(separator: "\\").last ?? ""
            guard exe.contains(#"\steam\"#), !exe.contains(#"\steamapps\"#), !name.hasPrefix("gameoverlayui") else { return nil }
            return pid
        }
    }
}
