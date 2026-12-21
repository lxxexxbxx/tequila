import AppKit
import Foundation
import ImageIO
import Observation
import TequilaKit

/// Windows 화면 안의 Steam 창 하나 (CEF 페이지 하나).
///
/// 화면은 스크린캐스트로 바뀔 때마다 받고, 2.5초 넘게 프레임이 없으면(화면이 멈춰 있거나 스크린캐스트가 안 될 때)
/// 화면 캡처로 한 번 더 확인한다. 캡처에도 답이 없으면 Steam 창이 닫히거나 숨은 것이다.
/// 입력은 한 줄로 세워 보낸 순서 그대로 Steam에 간다
@MainActor @Observable
final class SteamWindow: Identifiable {
    let id: String
    private(set) var page: SteamViewer.Page
    /// 지금 화면
    private(set) var image: CGImage?
    /// 페이지 크기 (CSS 픽셀, 입력 좌표 기준)
    private(set) var pageSize: CGSize = .zero
    /// Steam 쪽에서 창이 닫히거나 숨어 화면을 주지 않는다
    private(set) var hidden = false
    /// 입력기에서 조합 중인 글자 (한글 등). Steam에는 조합이 끝나야 간다
    var markedText = ""

    /// Windows 화면 안의 자리 (왼쪽 위, 바탕화면 좌표)와 크기. 크기가 0이면 처음 프레임을 받을 때 정한다
    var origin: CGPoint = .zero
    var size: CGSize = .zero
    var minimized = false
    var maximized = false

    /// Wine 화면 위 자리 (CSS 픽셀). 메인 창 안에 겹쳐 놓인 페이지(상점 등)를 찾는 데 쓴다
    private(set) var screenRect: CGRect?
    /// 이 페이지를 겹쳐 놓은 창. 있으면 혼자 창이 되지 않고 그 창 안에 그린다
    var parentID: String?
    /// 자리를 한 번이라도 물어봤다 (그 전에는 겹쳐 놓인 페이지인지 몰라 띄우지 않는다)
    private(set) var positioned = false

    @ObservationIgnored private var session: CDPSession?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var inputs: AsyncStream<@Sendable (CDPSession) async -> Void>.Continuation?
    @ObservationIgnored private var lastFrame = Date.distantPast

    init(page: SteamViewer.Page) {
        id = page.id
        self.page = page
    }

    var title: String { page.title.isEmpty ? "Steam" : page.title }
    /// Steam이 따로 만든 창인가 (아니면 다른 창 안에 겹쳐 놓는 웹 페이지)
    var isPopupWindow: Bool { SteamScreen.isPopupWindow(url: page.url) }
    var isClosed: Bool { session == nil }

    func update(_ page: SteamViewer.Page) { self.page = page }

    // MARK: 연결

    func connect() {
        guard session == nil, let url = page.socketURL else { return }
        let session = CDPSession(url: url)
        self.session = session
        let (stream, continuation) = AsyncStream.makeStream(of: (@Sendable (CDPSession) async -> Void).self)
        inputs = continuation
        tasks = [
            Task { await Self.receiveFrames(session, into: self) },
            Task { await self.watch(session) },
            Task {
                for await send in stream { await send(session) }
            },
        ]
        Task {
            // 스크린캐스트가 안 되는 CEF여도 watch가 화면 캡처로 이어 간다
            try? await session.startScreencast()
        }
    }

    func disconnect() {
        tasks.forEach { $0.cancel() }
        tasks = []
        inputs?.finish()
        inputs = nil
        if let session {
            Task {
                await session.stopScreencast()
                await session.close()
            }
        }
        session = nil
    }

    /// 프레임을 받는 대로 풀어서 화면을 바꾼다. 받았다고 알려야(ack) 다음 프레임이 온다
    nonisolated private static func receiveFrames(_ session: CDPSession, into window: SteamWindow) async {
        for await event in session.events {
            guard let frame = SteamScreen.Frame.decode(event) else { continue }
            await session.ackScreencastFrame(frame.sessionId)
            guard let data = frame.jpeg, let image = decode(data) else { continue }
            let size = frame.cssSize
            await window.show(image, pageSize: size)
        }
        await window.connectionLost()
    }

    nonisolated private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        // 그릴 때가 아니라 지금(백그라운드에서) 풀어 둔다
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    private func show(_ image: CGImage, pageSize: CGSize) {
        self.image = image
        if pageSize.width > 0, pageSize.height > 0 { self.pageSize = pageSize }
        lastFrame = Date()
        hidden = false
    }

    private func connectionLost() {
        session = nil
        inputs?.finish()
        inputs = nil
    }

    /// 프레임이 한동안 없으면 화면 캡처로 확인한다 (멈춘 화면은 프레임이 오지 않는다)
    private func watch(_ session: CDPSession) async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, Date().timeIntervalSince(lastFrame) > 2.5 else { continue }
            do {
                let png = try await session.screenshot()
                guard let image = Self.decode(png) else { continue }
                show(image, pageSize: CGSize(width: image.width, height: image.height))
            } catch is CDPSession.Timeout {
                hidden = true
                image = nil
            } catch {
                connectionLost()
                return
            }
        }
    }

    func refreshPosition() async {
        guard let session else { return }
        let rect = await session.screenRect()
        if let rect, rect != screenRect { screenRect = rect }
        positioned = true
    }

    // MARK: 입력

    /// 순서를 지켜 보낸다
    func send(_ action: @escaping @Sendable (CDPSession) async -> Void) {
        inputs?.yield(action)
    }
}

/// Windows 화면의 Steam 상태: 보틀 하나의 Steam을 지켜보며 창 목록을 맞춘다
@MainActor @Observable
final class SteamDesktop {
    enum Phase: Equatable {
        case checking
        /// 윈도우용 Steam이 설치된 보틀이 없다
        case noSteam
        /// Steam이 꺼져 있다
        case off
        /// 켜져 있지만 디버깅 포트가 닫혀 있다 (창 보기 없이 켰다)
        case withoutViewer
        /// 켜져 있고 디버깅 포트는 아직 닫혀 있지만 Steam이 스스로 업데이트하는 중 (처음 설치한 뒤 등). 다시 켜라고 하지 않는다
        case updating(SteamClient.Update)
        case connected
        case failed(String)
    }

    var bottle: String?
    private(set) var phase: Phase = .checking
    private(set) var status: SteamClient.Status = .notRunning
    /// 앞에 있는 창이 뒤에 (그리는 순서)
    private(set) var windows: [SteamWindow] = []
    var focusedID: String?

    func window(_ id: String) -> SteamWindow? { windows.first { $0.id == id } }

    /// 혼자 창이 되는 것 (다른 창 안에 겹쳐 놓인 페이지는 빼고). 자리를 모르는 웹 페이지는 알 때까지 기다린다
    var topLevel: [SteamWindow] {
        windows.filter { $0.parentID == nil && ($0.isPopupWindow || $0.positioned) }
    }

    /// `window` 안에 겹쳐 그릴 페이지 (그리는 순서대로)
    func children(of window: SteamWindow) -> [SteamWindow] {
        windows.filter { $0.parentID == window.id }
    }

    /// Steam 창을 앞으로 할 때마다 늘어난다 (Windows 화면이 Tequila 창을 그 뒤로 보낸다)
    private(set) var focusSerial = 0

    func focus(_ window: SteamWindow) {
        if let parentID = window.parentID, let parent = self.window(parentID) { return focus(parent) }
        window.minimized = false
        focusedID = window.id
        focusSerial += 1
        if let index = windows.firstIndex(where: { $0 === window }), index != windows.count - 1 {
            windows.append(windows.remove(at: index))
        }
    }

    /// 숨긴 Steam이 앞으로 나오려 할 때마다 늘어난다. 창이 Windows 화면으로 바꿔 보인다
    private(set) var raiseRequests = 0
    /// Steam 자신의 Wine 프로세스 (게임 빼고). 앱이 켜져 있는 동안 이들의 맥 창을 숨긴다
    @ObservationIgnored private var clientApps: Set<pid_t> = []
    /// 한 번이라도 숨긴 것 (앱을 끌 때 다시 보이려고)
    @ObservationIgnored private var hiddenApps: Set<pid_t> = []

    /// 창이 열려 있는 동안 돈다 (뷰의 `.task`). 끝나면 연결을 모두 닫고 숨긴 Steam 창을 다시 보인다
    func run(library: Library) async {
        let observers = watchClientApps()
        let hider = Task { await keepClientAppsHidden() }
        defer {
            hider.cancel()
            observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
            showClientApps()
        }
        var lastStatus = Date.distantPast
        while !Task.isCancelled {
            if bottle == nil || !library.steamBottles.contains(bottle!) { bottle = library.steamBottles.first }
            guard let bottle else {
                phase = .noSteam
                closeAll()
                try? await Task.sleep(for: .seconds(2))
                continue
            }
            if Date().timeIntervalSince(lastStatus) > 3 {
                lastStatus = Date()
                let client = library.steamClient(bottle)
                status = await Task.detached { client.status() }.value
            }
            await refresh(library: library, bottle: bottle)
            try? await Task.sleep(for: .milliseconds(1500))
        }
        closeAll()
    }

    private func refresh(library: Library, bottle: String) async {
        do {
            guard let list = try await SteamViewer.pages() else {
                closeAll()
                let client = library.steamClient(bottle)
                let (running, update) = await Task.detached { () -> (Bool, SteamClient.Update?) in
                    let running = client.isRunning()
                    return (running, running ? client.update() : nil)
                }.value
                phase = !running ? .off : update.map { .updating($0) } ?? .withoutViewer
                return
            }
            phase = .connected
            sync(SteamViewer.viewable(list))
            await arrange()
            await hideClientApps(library.steamClient(bottle))
        } catch {
            closeAll()
            phase = .failed((error as? TequilaError)?.message ?? error.localizedDescription)
        }
    }

    /// 새 페이지는 창으로 열고, 없어진 페이지의 창은 닫는다. 끊긴 창은 다시 붙인다
    private func sync(_ pages: [SteamViewer.Page]) {
        let ids = Set(pages.map(\.id))
        for window in windows where !ids.contains(window.id) { window.disconnect() }
        windows.removeAll { !ids.contains($0.id) }
        for (index, page) in pages.enumerated() {
            if let window = window(page.id) {
                window.update(page)
                if window.isClosed { window.connect() }
            } else {
                let window = SteamWindow(page: page)
                // 처음 크기는 첫 프레임을 받을 때 정하고, 자리는 조금씩 비켜 놓는다
                window.origin = CGPoint(x: 60 + Double(index) * 36, y: 40 + Double(index) * 30)
                windows.insert(window, at: 0)
                window.connect()
                if page.title == "Steam" || focusedID == nil { focus(window) }
            }
        }
        if let focusedID, window(focusedID) == nil { self.focusedID = windows.last?.id }
    }

    /// 페이지마다 자리를 물어 겹쳐 놓인 페이지의 부모 창을 정한다
    private func arrange() async {
        await withTaskGroup(of: Void.self) { group in
            for window in windows { group.addTask { await window.refreshPosition() } }
        }
        let popups = windows.filter(\.isPopupWindow).compactMap { window in window.screenRect.map { (id: window.id, rect: $0) } }
        for window in windows {
            let parent = window.isPopupWindow ? nil : window.screenRect.flatMap { SteamScreen.parent(of: $0, among: popups) }
            if parent != window.parentID { window.parentID = parent }
        }
        if let focusedID, let focused = window(focusedID), focused.parentID != nil { focus(focused) }
    }

    /// Steam이 맥에 따로 띄우는 창(Wine이 만든 창, CEF 화면은 검게 나온다)을 숨겨 Steam은 Windows 화면 안에서만 쓰게 한다.
    /// 숨겨도 CEF는 계속 그리고 스크린캐스트·입력도 그대로 간다. 게임 프로세스는 건드리지 않는다.
    /// 여기서는 Steam 프로세스 목록(`ps`)만 새로 하고, 숨기기는 `keepClientAppsHidden`이 자주 한다
    private func hideClientApps(_ client: SteamClient) async {
        clientApps = Set(await Task.detached { client.clientProcessIDs() }.value)
        hiddenApps = hiddenApps.filter { NSRunningApplication(processIdentifier: $0) != nil }
        hideVisibleClientApps()
    }

    /// 화면에 창이 올라온 Steam 프로세스(라이브러리 없이 켠 것)를 숨긴다. Steam이 자기 창을 다시 보이면(메인 창 열기, 페이지 이동 등) 검은 창이 잠깐 보이므로
    /// 0.25초마다 본다. 창 목록(제목 없이 주인 pid만)은 화면 기록 권한 없이 읽힌다
    private func hideVisibleClientApps() {
        guard !clientApps.isEmpty else { return }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let visible = Set(windows.compactMap { $0[kCGWindowOwnerPID as String] as? pid_t }).intersection(clientApps)
        for pid in visible {
            // Dock 아이콘 없이 켠 Steam(SteamNoDock)은 라이브러리가 창을 투명하게 둔다. 맥은 그런 액세서리 앱의 숨기기를 늘 들어주지 않는다
            guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular else { continue }
            hiddenApps.insert(pid)
            app.hide()
        }
    }

    private func keepClientAppsHidden() async {
        while !Task.isCancelled {
            hideVisibleClientApps()
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// 숨긴 Steam 앱이 다시 보이거나 앞으로 나오면(새 창을 띄우거나 Dock 아이콘을 눌렀을 때) 곧바로 다시 숨기고 Windows 화면을 앞으로.
    /// 돌려준 관찰자는 `NSWorkspace.shared.notificationCenter`에서 지운다
    private func watchClientApps() -> [NSObjectProtocol] {
        let center = NSWorkspace.shared.notificationCenter
        return [NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didActivateApplicationNotification].map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                let pid = app.processIdentifier
                MainActor.assumeIsolated {
                    guard let self, self.clientApps.contains(pid) else { return }
                    NSRunningApplication(processIdentifier: pid)?.hide()
                    if name == NSWorkspace.didActivateApplicationNotification {
                        self.raiseRequests += 1
                        NSApp.activate()
                        NSApp.windows.first { $0.isVisible && $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
                    }
                }
            }
        }
    }

    private func showClientApps() {
        for pid in hiddenApps { NSRunningApplication(processIdentifier: pid)?.unhide() }
        hiddenApps = []
    }

    func closeAll() {
        windows.forEach { $0.disconnect() }
        windows = []
    }
}
