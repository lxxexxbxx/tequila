import AppKit
import CoreMedia
import Foundation
import IOSurface
import Observation
@preconcurrency import ScreenCaptureKit
import TequilaKit

/// Windows 화면 안의 클라이언트 창 하나 (STOVE 등의 Wine 창 하나).
///
/// 맥 창은 라이브러리(capture)가 바탕화면 그림 아래 층에 숨겨 두고, 여기서 ScreenCaptureKit으로 그 창 화면을 받는다.
/// 자리는 Wine 창의 화면 자리를 그대로 쓴다 (바탕화면 왼쪽 위 = 화면 왼쪽 위). 그래야 Wine이 띄우는 메뉴·목록 창이 제자리에 온다
@MainActor @Observable
final class ClientWindow: Identifiable {
    let id: Int
    let pid: pid_t
    let client: ClientApp
    private(set) var title: String
    /// 화면 자리 (왼쪽 위 기준 포인트)
    private(set) var frame: CGRect
    /// 최소화됨 (작업 표시줄에만 남는다)
    private(set) var minimized: Bool
    /// 지금 화면 (IOSurface)
    private(set) var surface: IOSurfaceRef?

    /// 사용자가 이 창을 눌렀다. 그 뒤로는 자리를 바꾸지 않는다
    @ObservationIgnored var touched = false
    /// 새 창을 안으로 옮기는 일은 이때까지만, 한 번 옮기면 잠시 쉬었다가 (STOVE는 켜지는 동안 옮긴 자리를 되돌린다)
    @ObservationIgnored let settlesUntil = Date.now.addingTimeInterval(90)
    @ObservationIgnored var nextMove = Date.distantPast

    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private var receiver: ClientFrameReceiver?
    @ObservationIgnored private var streamSize: CGSize = .zero

    init(id: Int, pid: pid_t, client: ClientApp, title: String, frame: CGRect, minimized: Bool) {
        self.minimized = minimized
        self.id = id
        self.pid = pid
        self.client = client
        self.title = title
        self.frame = frame
    }

    var displayTitle: String { title.isEmpty ? client.name : title }

    func update(title: String, frame: CGRect, minimized: Bool) {
        if minimized != self.minimized { self.minimized = minimized }
        if title != self.title { self.title = title }
        if frame != self.frame { self.frame = frame }
    }

    // MARK: 캡처

    /// 캡처를 시작하거나 크기가 바뀌었으면 맞춘다
    func capture(_ window: SCWindow) async {
        let size = frame.size
        guard size.width >= 1, size.height >= 1 else { return }
        let configuration = Self.configuration(size: size)
        if let stream {
            guard size != streamSize else { return }
            streamSize = size
            try? await stream.updateConfiguration(configuration)
            return
        }
        let receiver = ClientFrameReceiver { [weak self] surface in
            Task { @MainActor in self?.surface = surface.value }
        }
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration, delegate: nil)
        do {
            try stream.addStreamOutput(receiver, type: .screen, sampleHandlerQueue: ClientFrameReceiver.queue)
            self.stream = stream
            self.receiver = receiver
            streamSize = size
            try await stream.startCapture()
        } catch {
            self.stream = nil
            self.receiver = nil
        }
    }

    func stop() {
        if let stream { Task { try? await stream.stopCapture() } }
        stream = nil
        receiver = nil
    }

    private static func configuration(size: CGSize) -> SCStreamConfiguration {
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int(size.width * scale))
        configuration.height = max(1, Int(size.height * scale))
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.showsCursor = false
        // 켜 두면(기본값) 안내 창이 떠 있는 동안 어느 창을 캡처하든 부모·자식 창 묶음이 통째로 찍힌다: 창마다 따로 그리므로 화면 속 화면이 된다
        if #available(macOS 14.2, *) { configuration.includeChildWindows = false }
        configuration.backgroundColor = .clear
        configuration.shouldBeOpaque = false
        configuration.queueDepth = 4
        return configuration
    }

    // MARK: 입력

    func send(_ line: String?) {
        guard let line else { return }
        ClientInput.send(line, to: pid)
    }
}

/// IOSurface는 Sendable이 아니지만 받은 뒤로는 읽기만 한다
struct SurfaceBox: @unchecked Sendable { let value: IOSurfaceRef }

/// ScreenCaptureKit 프레임을 받아 다 그려진 것만 넘긴다
final class ClientFrameReceiver: NSObject, SCStreamOutput, @unchecked Sendable {
    static let queue = DispatchQueue(label: "tequila.client-capture", qos: .userInteractive)
    private let onFrame: @Sendable (SurfaceBox) -> Void

    init(onFrame: @escaping @Sendable (SurfaceBox) -> Void) { self.onFrame = onFrame }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer),
              let surface = CVPixelBufferGetIOSurface(pixels)?.takeUnretainedValue() else { return }
        onFrame(SurfaceBox(value: surface))
    }
}

/// 라이브러리의 입력 소켓으로 한 줄씩 보낸다 (데이터그램)
enum ClientInput {
    private static let fd: Int32 = socket(AF_UNIX, SOCK_DGRAM, 0)

    static func send(_ line: String, to pid: pid_t) {
        let path = ClientCapture.socket(pid: pid).path
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard path.utf8.count < capacity else { return }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: path.utf8)
            buffer[path.utf8.count] = 0
        }
        let bytes = Array(line.utf8)
        _ = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                sendto(fd, bytes, bytes.count, 0, address, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }
}

/// Windows 화면의 클라이언트 창들: 라이브러리가 숨겨 둔 층의 Wine 창을 찾아 캡처한다
@MainActor @Observable
final class ClientDesktop {
    /// 뒤에서 앞 순서 (그리는 순서)
    private(set) var windows: [ClientWindow] = []
    var focusedID: Int?
    /// 화면 기록 권한이 없어 창을 보일 수 없다
    private(set) var needsPermission = false
    /// 클라이언트 창을 앞으로 할 때마다 늘어난다 (Windows 화면이 다른 창을 그 뒤로 보낸다)
    private(set) var focusSerial = 0
    /// 지금 바탕화면 크기 (새 창이 넘치면 안으로 옮긴다)
    var bounds: CGSize = .zero

    /// 본 창 (작업 표시줄에 올리고 자리를 잡아 줄 창). 안내 창과 뒤를 어둡게 하는 막은 빠진다
    private(set) var primaryIDs: Set<Int> = []
    var primaries: [ClientWindow] { windows.filter { primaryIDs.contains($0.id) } }
    @ObservationIgnored private var placed: Set<Int> = []
    @ObservationIgnored private var permissionAsked = false
    /// 이 층에 창을 둔 프로세스가 어느 클라이언트인지 (nil이면 클라이언트가 아니다: macOS 배경화면 등)
    @ObservationIgnored private var owners: [pid_t: ClientApp?] = [:]

    func window(_ id: Int) -> ClientWindow? { windows.first { $0.id == id } }

    /// 이 본 창이나 여기 딸린 창(안내 창 등)이 앞에 있나
    func isFocused(_ primary: ClientWindow) -> Bool {
        guard !primary.minimized, let focusedID else { return false }
        if focusedID == primary.id { return true }
        return window(focusedID).map { isAttached($0, to: primary) } ?? false
    }

    private func isAttached(_ window: ClientWindow, to primary: ClientWindow) -> Bool {
        !primaryIDs.contains(window.id) && window.pid == primary.pid
            && primary.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY))
    }

    /// 앞으로 (최소화했으면 되돌린다)
    func focus(_ window: ClientWindow) {
        if window.minimized { window.send(ClientCapture.restore(window: window.id)) }
        focusedID = window.id
        focusSerial += 1
    }

    /// 창이 열려 있는 동안 돈다 (뷰의 `.task`)
    func run(library: Library) async {
        let runner = library.runner
        defer { closeAll() }
        ClientCapture.removeStaleSockets()
        while !Task.isCancelled {
            await refresh(runner: runner)
            try? await Task.sleep(for: .milliseconds(windows.isEmpty ? 1500 : 400))
        }
    }

    private func refresh(runner: any ProcessRunner) async {
        let layer = Self.windowsInClientLayer()
        await identify(Set(layer.map(\.pid)), runner: runner)
        let found = layer.compactMap { info in (owners[info.pid] ?? nil).map { (info: info, client: $0) } }
        guard !found.isEmpty else {
            needsPermission = false
            closeAll()
            return
        }
        guard CGPreflightScreenCaptureAccess() else {
            needsPermission = true
            if !permissionAsked {
                permissionAsked = true
                CGRequestScreenCaptureAccess()
            }
            closeAll()
            return
        }
        needsPermission = false
        // 앞에서 뒤 순서로 오므로 뒤집어 그린다
        let ordered = Array(found.reversed())
        let ids = Set(ordered.map(\.info.id))
        var opened: ClientWindow?
        for window in windows where !ids.contains(window.id) { window.stop() }
        var next: [ClientWindow] = []
        for (info, client) in ordered {
            if let existing = window(info.id) {
                existing.update(title: info.title, frame: info.frame, minimized: info.minimized)
                next.append(existing)
            } else {
                let window = ClientWindow(id: info.id, pid: info.pid, client: client, title: info.title, frame: info.frame, minimized: info.minimized)
                next.append(window)
                if window.isMain, !window.minimized { opened = window }
            }
        }
        windows = next
        // 새로 뜬 큰 창은 앞으로 (메뉴·말풍선은 순서를 바꾸지 않는다)
        if let opened { focus(opened) }
        let primaryIDs = ClientWindowGroups.primaries(windows.filter(\.isMain).map { .init(id: $0.id, pid: $0.pid, frame: $0.frame) },
                                                      known: self.primaryIDs)
        if primaryIDs != self.primaryIDs { self.primaryIDs = primaryIDs }
        placed = placed.intersection(ids)
        placeNewWindows()
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return }
        for window in windows where !window.minimized {
            guard let shareable = content.windows.first(where: { Int($0.windowID) == window.id }) else { continue }
            await window.capture(shareable)
        }
    }

    /// 처음 보는 프로세스만 명령 줄로 알아본다
    private func identify(_ pids: Set<pid_t>, runner: any ProcessRunner) async {
        owners = owners.filter { pids.contains($0.key) }
        for pid in pids where owners[pid] == nil {
            let command = await Task.detached {
                (try? runner.run(ProcessRequest(
                    executable: "/bin/ps", arguments: ["-p", "\(pid)", "-o", "command="], output: .capture)))?.stdout ?? ""
            }.value
            owners.updateValue(ClientApp.owner(ofCommand: command), forKey: pid)
        }
    }

    /// 바탕화면보다 큰 클라이언트 창이 새로 뜨면 Tequila 창을 그만큼 늘린다 (맥 화면을 넘지 않게). 늘렸으면 true
    private func growToFit() -> Bool {
        let new = primaries.filter { !$0.minimized && !placed.contains($0.id) }
        let extraWidth = max(0, (new.map(\.frame.width).max() ?? 0) - bounds.width)
        let extraHeight = max(0, (new.map(\.frame.height).max() ?? 0) - bounds.height)
        guard extraWidth > 0 || extraHeight > 0,
              let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true }),
              !window.styleMask.contains(.fullScreen), let screen = window.screen?.visibleFrame else { return false }
        var frame = window.frame
        let top = frame.maxY
        frame.size.width = max(frame.width, min(frame.width + extraWidth, screen.width))
        frame.size.height = max(frame.height, min(frame.height + extraHeight, screen.height))
        guard frame.size != window.frame.size else { return false }
        frame.origin.y = max(screen.minY, top - frame.height)
        frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
        window.setFrame(frame, display: true, animate: false)
        return true
    }

    /// 바탕화면 밖으로 나간 새 본 창은 안으로 옮긴다. 켜지는 동안 되돌아가면 다시 옮기고, 사용자가 누른 창은 그대로 둔다.
    /// 거기 딸린 창(안내 창, 막)은 저절로 따라오지 않으므로 같은 거리만큼 옮긴다
    private func placeNewWindows() {
        guard bounds.width > 0 else { return }
        // 늘렸으면 바탕화면 크기(bounds)가 바뀐 다음 차례에 자리를 잡는다
        if growToFit() { return }
        let now = Date.now
        for window in primaries where !window.minimized {
            placed.insert(window.id)
            let frame = window.frame
            guard !window.touched, now < window.settlesUntil, now >= window.nextMove,
                  let target = ClientPlacement.target(frame: frame, bounds: bounds) else { continue }
            window.nextMove = now.addingTimeInterval(2)
            let (x, y) = (target.x, target.y)
            window.send(ClientCapture.move(window: window.id, x: x, y: y))
            let moves = windows.filter { !$0.minimized && isAttached($0, to: window) }.map {
                ($0, ClientCapture.move(window: $0.id, x: $0.frame.minX + x - frame.minX, y: $0.frame.minY + y - frame.minY))
            }
            guard !moves.isEmpty else { continue }
            // 본 창과 한꺼번에 옮기면 Wine이 딸린 창을 옛 자리로 되돌린다: 본 창이 자리를 잡은 뒤에
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                for (other, move) in moves { other.send(move) }
            }
        }
    }

    func closeAll() {
        windows.forEach { $0.stop() }
        windows = []
        primaryIDs = []
        placed = []
    }

    struct Found {
        let id: Int
        let pid: pid_t
        let title: String
        let frame: CGRect
        let minimized: Bool
    }

    /// 라이브러리가 클라이언트를 숨기는 층의 창 (앞에서 뒤 순서). macOS 배경화면의 창도 섞여 온다. 창 목록은 권한 없이도 읽힌다 (제목은 권한이 있어야 온다)
    nonisolated static func windowsInClientLayer() -> [Found] {
        // 앞뒤 순서는 화면 위 창 목록에만 있다. 최소화한 창은 화면에서 내려가 있어 전체 목록에서 찾아 맨 뒤에 붙인다
        windows([.optionOnScreenOnly], level: ClientCapture.windowLevel) + windows([.optionAll], level: ClientCapture.minimizedLevel)
    }

    private nonisolated static func windows(_ option: CGWindowListOption, level: Int) -> [Found] {
        let list = CGWindowListCopyWindowInfo(option, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == level,
                  let id = info[kCGWindowNumber as String] as? Int,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width > 1, frame.height > 1,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { return nil }
            return Found(id: id, pid: pid, title: info[kCGWindowName as String] as? String ?? "", frame: frame,
                         minimized: level == ClientCapture.minimizedLevel)
        }
    }
}
