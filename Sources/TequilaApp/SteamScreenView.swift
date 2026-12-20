import AppKit
import SwiftUI
import TequilaKit

/// Steam 창 화면 하나. 받은 프레임을 그리고, 마우스·휠·키보드·입력기(한글) 입력을 그대로 Steam에 보낸다
struct SteamScreenView: NSViewRepresentable {
    let window: SteamWindow
    /// 누르면 이 창을 앞으로
    var onActivate: () -> Void = {}

    func makeNSView(context: Context) -> SteamScreenNSView {
        let view = SteamScreenNSView()
        view.window_ = window
        view.onActivate = onActivate
        return view
    }

    func updateNSView(_ view: SteamScreenNSView, context: Context) {
        view.window_ = window
        view.onActivate = onActivate
        view.show(window.image)
    }
}

final class SteamScreenNSView: NSView, @preconcurrency NSTextInputClient {
    weak var window_: SteamWindow?
    var onActivate: () -> Void = {}
    private var buttons = 0
    private var lastMove = Date.distantPast

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.magnificationFilter = .linear
        layer?.minificationFilter = .trilinear
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ image: CGImage?) {
        if layer?.contents as AnyObject? !== image { layer?.contents = image }
    }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    // MARK: 마우스

    private func pagePoint(_ event: NSEvent) -> CGPoint? {
        guard let window = window_, window.pageSize.width > 0 else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        return SteamScreen.pagePoint(point, viewBounds: bounds, page: window.pageSize, flipped: isFlipped)
    }

    private func modifiers(_ event: NSEvent) -> Int {
        let flags = event.modifierFlags
        return SteamScreen.modifiers(shift: flags.contains(.shift), control: flags.contains(.control),
                                     option: flags.contains(.option), command: flags.contains(.command))
    }

    private func mouse(_ type: String, _ event: NSEvent, button: SteamScreen.MouseButton) {
        guard let point = pagePoint(event) else { return }
        let buttons = self.buttons
        let clicks = type == "mouseMoved" ? 0 : event.clickCount
        let mods = modifiers(event)
        window_?.send { await $0.mouse(type, x: point.x, y: point.y, button: button, buttons: buttons, clickCount: clicks, modifiers: mods) }
    }

    private func press(_ event: NSEvent, _ button: SteamScreen.MouseButton) {
        onActivate()
        self.window?.makeFirstResponder(self)
        buttons |= button.bit
        mouse("mousePressed", event, button: button)
    }

    private func release(_ event: NSEvent, _ button: SteamScreen.MouseButton) {
        buttons &= ~button.bit
        mouse("mouseReleased", event, button: button)
    }

    /// 마우스 이동은 잦으니 초당 60번까지만 (호버 효과에는 충분하다)
    private func move(_ event: NSEvent) {
        guard Date().timeIntervalSince(lastMove) > 1.0 / 60 else { return }
        lastMove = Date()
        let button: SteamScreen.MouseButton = buttons & 1 != 0 ? .left : (buttons & 2 != 0 ? .right : .none)
        mouse("mouseMoved", event, button: button)
    }

    override func mouseDown(with event: NSEvent) { press(event, .left) }
    override func mouseUp(with event: NSEvent) { release(event, .left) }
    override func rightMouseDown(with event: NSEvent) { press(event, .right) }
    override func rightMouseUp(with event: NSEvent) { release(event, .right) }
    override func otherMouseDown(with event: NSEvent) { press(event, .middle) }
    override func otherMouseUp(with event: NSEvent) { release(event, .middle) }
    override func mouseMoved(with event: NSEvent) { move(event) }
    override func mouseDragged(with event: NSEvent) { move(event) }
    override func rightMouseDragged(with event: NSEvent) { move(event) }

    override func scrollWheel(with event: NSEvent) {
        guard let point = pagePoint(event) else { return }
        // 맥은 내용이 움직이는 방향, CDP는 스크롤하는 방향. 휠(정밀하지 않은 것)은 한 칸을 크게
        let factor: Double = event.hasPreciseScrollingDeltas ? 1 : 40
        let dx = -event.scrollingDeltaX * factor
        let dy = -event.scrollingDeltaY * factor
        guard dx != 0 || dy != 0 else { return }
        let mods = modifiers(event)
        window_?.send { await $0.wheel(x: point.x, y: point.y, deltaX: dx, deltaY: dy, modifiers: mods) }
    }

    // MARK: 키보드

    private func sendKey(_ key: SteamScreen.Key, modifiers: Int) {
        window_?.send { session in
            await session.key(key, down: true, modifiers: modifiers)
            await session.key(key, down: false, modifiers: modifiers)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // ⌘ 단축키는 앱 메뉴보다 Steam이 먼저 받는다 (⌘Q·⌘W·⌘H·⌘M·⌘`는 맥 것으로 둔다)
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
        let shortcut = flags.contains(.command) || flags.contains(.control) || flags.contains(.option)
        if shortcut, !hasMarkedText() {
            // ⌘V는 맥 클립보드의 글자를 그대로 넣는다 (Wine 클립보드를 거치지 않게)
            if flags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "v",
               let text = NSPasteboard.general.string(forType: .string) {
                window_?.send { await $0.text(text) }
                return
            }
            if let key = SteamScreen.specialKey(macKeyCode: event.keyCode) ?? SteamScreen.shortcutKey(macKeyCode: event.keyCode) {
                sendKey(key, modifiers: modifiers(event))
                return
            }
        }
        // F1~F12는 입력기를 거치지 않는다
        if let key = SteamScreen.specialKey(macKeyCode: event.keyCode), (112...123).contains(key.windowsCode) {
            sendKey(key, modifiers: modifiers(event))
            return
        }
        // 나머지는 입력기를 거친다: 글자는 insertText로, Enter·방향키 등은 doCommand로 온다
        inputContext?.handleEvent(event)
    }

    // MARK: NSTextInputClient (한글 등 입력기)

    func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        window_?.markedText = ""
        guard !text.isEmpty else { return }
        window_?.send { await $0.text(text) }
    }

    override func doCommand(by selector: Selector) {
        guard let (key, shift) = SteamScreen.key(forCommand: NSStringFromSelector(selector)) else { return }
        sendKey(key, modifiers: shift ? 8 : 0)
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        window_?.markedText = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
    }

    func unmarkText() { window_?.markedText = "" }
    func hasMarkedText() -> Bool { !(window_?.markedText.isEmpty ?? true) }
    func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func markedRange() -> NSRange {
        let length = (window_?.markedText as NSString?)?.length ?? 0
        return length > 0 ? NSRange(location: 0, length: length) : NSRange(location: NSNotFound, length: 0)
    }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func characterIndex(for point: NSPoint) -> Int { 0 }

    /// 입력기 후보 창 자리: 화면 아래쪽 가운데
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let window = self.window else { return .zero }
        let local = NSRect(x: bounds.midX, y: bounds.minY + 40, width: 1, height: 20)
        return window.convertToScreen(convert(local, to: nil))
    }
}
