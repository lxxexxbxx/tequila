import AppKit
import SwiftUI
import TequilaKit

/// 클라이언트 창 화면 하나. 캡처한 화면을 그리고, 마우스·휠·키보드·입력기(한글) 입력을 라이브러리 소켓으로 Wine 창에 보낸다
struct ClientScreenView: NSViewRepresentable {
    let window: ClientWindow
    /// 누르면 이 창을 앞으로
    var onActivate: () -> Void = {}

    func makeNSView(context: Context) -> ClientScreenNSView {
        let view = ClientScreenNSView()
        view.window_ = window
        view.onActivate = onActivate
        return view
    }

    func updateNSView(_ view: ClientScreenNSView, context: Context) {
        view.window_ = window
        view.onActivate = onActivate
        view.show(window.surface)
    }
}

final class ClientScreenNSView: NSView, @preconcurrency NSTextInputClient {
    weak var window_: ClientWindow?
    var onActivate: () -> Void = {}
    private var pressed: Int?
    private var lastMove = Date.distantPast
    private var markedText = ""

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resize
        // 메뉴·말풍선 창은 둘레가 투명하다: 검게 깔지 않는다
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.magnificationFilter = .linear
        layer?.minificationFilter = .linear
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ surface: IOSurfaceRef?) {
        // 캡처는 같은 IOSurface를 돌려 가며 쓰므로 같은 것이어도 다시 넣는다
        if let surface { layer?.contents = surface }
    }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    // MARK: 마우스

    /// 이 뷰 안의 점 → 화면 왼쪽 위 기준 포인트 (Wine 창 자리 기준)
    private func screenPoint(_ event: NSEvent) -> CGPoint? {
        guard let window = window_, bounds.width > 0, bounds.height > 0 else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        let frame = window.frame
        let y = isFlipped ? point.y : bounds.height - point.y
        return CGPoint(x: frame.minX + point.x * frame.width / bounds.width, y: frame.minY + y * frame.height / bounds.height)
    }

    private func flags(_ event: NSEvent) -> UInt {
        event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue
    }

    private func mouse(_ kind: ClientCapture.MouseKind, _ event: NSEvent, button: Int) {
        guard let window = window_, let point = screenPoint(event) else { return }
        let clicks = kind == .move || kind == .drag ? 0 : event.clickCount
        window.send(ClientCapture.mouse(window: window.id, kind, x: point.x, y: point.y, button: button, clicks: clicks, flags: flags(event)))
    }

    private func press(_ event: NSEvent, _ button: Int) {
        onActivate()
        self.window?.makeFirstResponder(self)
        pressed = button
        mouse(.down, event, button: button)
    }

    private func release(_ event: NSEvent, _ button: Int) {
        pressed = nil
        mouse(.up, event, button: button)
    }

    /// 마우스 이동은 잦으니 초당 60번까지만
    private func move(_ event: NSEvent) {
        guard Date().timeIntervalSince(lastMove) > 1.0 / 60 else { return }
        lastMove = Date()
        if let pressed { mouse(.drag, event, button: pressed) } else { mouse(.move, event, button: 0) }
    }

    override func mouseDown(with event: NSEvent) {
        window_?.touched = true
        press(event, 0)
    }
    override func mouseUp(with event: NSEvent) { release(event, 0) }
    override func rightMouseDown(with event: NSEvent) { press(event, 1) }
    override func rightMouseUp(with event: NSEvent) { release(event, 1) }
    override func otherMouseDown(with event: NSEvent) { press(event, 2) }
    override func otherMouseUp(with event: NSEvent) { release(event, 2) }
    override func mouseMoved(with event: NSEvent) { move(event) }
    override func mouseDragged(with event: NSEvent) { move(event) }
    override func rightMouseDragged(with event: NSEvent) { move(event) }
    override func otherMouseDragged(with event: NSEvent) { move(event) }

    override func scrollWheel(with event: NSEvent) {
        guard let window = window_, let point = screenPoint(event) else { return }
        // 휠(정밀하지 않은 것)은 한 칸을 크게
        let factor: Double = event.hasPreciseScrollingDeltas ? 1 : 40
        let dx = event.scrollingDeltaX * factor, dy = event.scrollingDeltaY * factor
        guard dx != 0 || dy != 0 else { return }
        window.send(ClientCapture.scroll(window: window.id, x: point.x, y: point.y, dx: dx, dy: dy))
    }

    // MARK: 키보드

    /// 입력기를 거치지 않고 키로 보내는 맥 키 코드 (Enter·Tab·지우기·Esc·방향·Home/End/PageUp/Down·F1~F12)
    static let specialKeys: Set<UInt16> = [36, 76, 48, 51, 117, 53, 123, 124, 125, 126, 115, 119, 116, 121,
                                            122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    /// 누르고 떼기. 수정키를 쥔 채였으면 끝에 수정키를 모두 놓는다 (Wine은 이벤트의 수정키 상태를 따라간다)
    private func sendKey(_ code: UInt16, flags: UInt) {
        guard let window = window_ else { return }
        window.send(ClientCapture.key(window: window.id, down: true, keyCode: code, flags: flags))
        window.send(ClientCapture.key(window: window.id, down: false, keyCode: code, flags: flags))
        if flags != 0 { window.send(ClientCapture.key(window: window.id, down: false, keyCode: 59, flags: 0)) }
    }

    private func sendText(_ text: String) {
        guard let window = window_ else { return }
        window.send(ClientCapture.text(window: window.id, text))
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // ⌘ 단축키는 앱 메뉴보다 클라이언트가 먼저 받는다 (⌘Q·⌘W·⌘H·⌘M·⌘`·⌘,는 맥 것으로 둔다)
        guard self.window?.firstResponder === self, event.type == .keyDown,
              event.modifierFlags.contains(.command) else { return super.performKeyEquivalent(with: event) }
        let reserved: Set<String> = ["q", "w", "h", "m", "`", ","]
        if let chars = event.charactersIgnoringModifiers?.lowercased(), reserved.contains(chars) {
            return super.performKeyEquivalent(with: event)
        }
        keyDown(with: event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags
        if flags.contains(.command) || flags.contains(.control), !hasMarkedText() {
            // ⌘V는 맥 클립보드의 글자를 그대로 넣는다. 다른 ⌘ 단축키는 윈도우처럼 Ctrl로
            if flags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "v",
               let text = NSPasteboard.general.string(forType: .string) {
                sendText(text)
                return
            }
            var windowsFlags = flags.intersection([.shift, .option, .control])
            if flags.contains(.command) { windowsFlags.insert(.control) }
            sendKey(event.keyCode, flags: windowsFlags.rawValue)
            return
        }
        if Self.specialKeys.contains(event.keyCode), !hasMarkedText() {
            sendKey(event.keyCode, flags: flags.intersection([.shift, .option]).rawValue)
            return
        }
        // 글자는 입력기를 거친다: 조합이 끝난 글자는 insertText로, 조합 중 Enter·방향키 등은 doCommand로 온다
        inputContext?.handleEvent(event)
    }

    // MARK: NSTextInputClient (한글 등 입력기)

    func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        markedText = ""
        guard !text.isEmpty else { return }
        sendText(text)
    }

    /// 입력기가 넘긴 명령(조합을 끝내며 누른 Enter 등)을 키로
    override func doCommand(by selector: Selector) {
        let keys: [String: (UInt16, NSEvent.ModifierFlags)] = [
            "insertNewline:": (36, []), "insertTab:": (48, []), "insertBacktab:": (48, .shift),
            "deleteBackward:": (51, []), "deleteForward:": (117, []), "cancelOperation:": (53, []),
            "moveLeft:": (123, []), "moveRight:": (124, []), "moveUp:": (126, []), "moveDown:": (125, []),
            "scrollPageUp:": (116, []), "scrollPageDown:": (121, []), "pageUp:": (116, []), "pageDown:": (121, []),
            "moveToBeginningOfLine:": (115, []), "moveToEndOfLine:": (119, []),
        ]
        guard let (code, flags) = keys[NSStringFromSelector(selector)] else { return }
        sendKey(code, flags: flags.rawValue)
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        markedText = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
    }

    func unmarkText() { markedText = "" }
    func hasMarkedText() -> Bool { !markedText.isEmpty }
    func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func markedRange() -> NSRange {
        let length = (markedText as NSString).length
        return length > 0 ? NSRange(location: 0, length: length) : NSRange(location: NSNotFound, length: 0)
    }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func characterIndex(for point: NSPoint) -> Int { 0 }

    /// 입력기 후보 창 자리: 창 아래쪽 가운데
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let window = self.window else { return .zero }
        let local = NSRect(x: bounds.midX, y: bounds.minY + 40, width: 1, height: 20)
        return window.convertToScreen(convert(local, to: nil))
    }
}

/// 바탕화면 위 클라이언트 창 하나: Wine 창 자리 그대로 (바탕화면 왼쪽 위 = 화면 왼쪽 위).
/// 클라이언트가 스스로 그리는 제목 막대·단추를 그대로 쓴다 (Wine이 맥 제목 막대를 붙인 창이면 그것도 화면에 같이 온다)
struct ClientWindowView: View {
    let window: ClientWindow
    let activate: () -> Void

    var body: some View {
        let frame = window.frame
        ClientScreenView(window: window, onActivate: activate)
            .frame(width: frame.width, height: frame.height)
            .opacity(window.surface == nil ? 0 : 1)
            .shadow(color: .black.opacity(window.isMain ? 0.45 : 0.25), radius: window.isMain ? 14 : 4, y: 4)
            .offset(x: frame.minX, y: frame.minY)
    }
}

extension ClientWindow {
    /// 작업 표시줄에 올릴 큰 창 (목록·메뉴·말풍선 같은 작은 창은 빼고)
    var isMain: Bool { frame.width >= 240 && frame.height >= 160 }
}
