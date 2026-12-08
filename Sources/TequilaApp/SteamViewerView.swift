import AppKit
import SwiftUI
import TequilaKit

/// Steam 창 보기: Wine에서 검게 나오는 윈도우용 Steam 창을 CEF 원격 디버깅으로 받아 보여 주고, 클릭·글자를 보낸다
struct SteamViewerView: View {
    static let windowID = "steam-viewer"
    @Environment(Library.self) private var library
    @State private var bottle: String?
    @State private var phase: Phase = .checking
    @State private var pages: [SteamViewer.Page] = []
    @State private var selectedPage: String?
    @State private var image: NSImage?
    @State private var pixelSize: CGSize = .zero
    @State private var session: CDPSession?
    @State private var loginStatus = ""
    @State private var text = ""
    @State private var showText = false
    @State private var confirmRestart = false
    @State private var refreshNow = 0
    /// 고른 창이 화면 캡처에 답하지 않는다 (Steam 창이 닫혀 있거나 숨어 있다)
    @State private var windowHidden = false

    enum Phase: Equatable {
        case checking
        /// Steam이 꺼져 있다
        case off
        /// 켜져 있지만 디버깅 포트가 닫혀 있다 (창 보기 없이 켰다)
        case withoutViewer
        case connected
        case failed(String)
    }

    var body: some View {
        let bottles = library.steamBottles
        VStack(spacing: 0) {
            header(bottles)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if phase == .connected {
                Divider()
                inputBar.padding(10)
            }
            Divider()
            footer.padding(10)
        }
        .frame(minWidth: 720, minHeight: 520)
        .onAppear { bottle = library.steamViewerBottle ?? bottles.first }
        .onChange(of: library.steamViewerBottle) { _, new in if let new { bottle = new } }
        .task(id: bottle) { await pollLoop() }
        .onDisappear { closeSession() }
        .confirmationDialog("Steam을 끄고 창 보기를 켠 채로 다시 켤까요?", isPresented: $confirmRestart) {
            Button("Steam 다시 켜기") {
                guard let bottle else { return }
                library.setSteamViewer(bottle, enabled: true)
                library.restartSteam(bottle)
            }
        } message: {
            Text("Steam에 정상 종료를 요청하고, 꺼지면 바로 다시 켭니다. 로그인 정보는 그대로라 보통 자동으로 다시 로그인됩니다.")
        }
    }

    // MARK: 위

    private func header(_ bottles: [String]) -> some View {
        HStack(spacing: 12) {
            if bottles.count > 1 {
                Picker("보틀", selection: $bottle) {
                    ForEach(bottles, id: \.self) { Text($0).tag(Optional($0)) }
                }
                .frame(maxWidth: 200)
            } else if let bottle {
                Text("보틀 \(bottle)").foregroundStyle(.secondary)
            }
            if phase == .connected && pages.count > 1 {
                Picker("화면", selection: $selectedPage) {
                    ForEach(pages) { Text($0.title.isEmpty ? $0.url : $0.title).tag(Optional($0.id)) }
                }
                .frame(maxWidth: 320)
            }
            if phase == .connected, let bottle {
                Button("메인 창 열기") { library.openSteamMainWindow(bottle); refreshNow += 1 }
                    .help("창 없이 켠 Steam의 메인 창을 엽니다 (맥에도 검은 창이 뜹니다)")
            }
            Spacer()
            Text(loginStatus).font(.callout).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(10)
    }

    // MARK: 가운데

    @ViewBuilder private var content: some View {
        if bottle == nil {
            message("Steam(윈도우)이 설치된 보틀이 없습니다", detail: "steam 보틀을 만들고 SteamSetup.exe를 실행해 Steam을 설치하세요.")
        } else if let bottle, library.steamRestarting.contains(bottle) {
            VStack(spacing: 8) {
                ProgressView()
                Text("Steam을 다시 켜는 중… (꺼지기를 기다린 뒤 창 보기를 켠 채로 켭니다)").foregroundStyle(.secondary)
            }
        } else {
            switch phase {
            case .checking:
                ProgressView()
            case .off:
                VStack(spacing: 12) {
                    message("Steam이 꺼져 있습니다", detail: "창 보기를 켠 채로 Steam을 켭니다. Steam 게임을 실행해도 Steam이 자동으로 켜집니다.")
                    Button("Steam 켜기 (창 보기)") {
                        guard let bottle else { return }
                        library.setSteamViewer(bottle, enabled: true)
                        library.startSteam(bottle)
                        phase = .checking
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .withoutViewer:
                VStack(spacing: 12) {
                    message("Steam이 창 보기 없이 켜져 있습니다", detail: "창을 보려면 Steam을 원격 디버깅(-cef-enable-debugging)을 켠 채로 다시 켜야 합니다.")
                    let gameRunning = bottle.map(library.isSteamGameRunning) ?? false
                    Button("Steam 다시 켜기 (창 보기)…") { confirmRestart = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(gameRunning)
                    if gameRunning {
                        Text("이 보틀에서 게임이 실행 중입니다. 게임을 끈 뒤 다시 켜세요.").font(.caption).foregroundStyle(.orange)
                    }
                }
            case .failed(let error):
                message("Steam 창을 가져오지 못했습니다", detail: error)
            case .connected:
                if windowHidden {
                    VStack(spacing: 12) {
                        message("Steam 창이 닫혀 있습니다", detail: "Steam은 창 없이 켜져 있습니다. 볼 창을 위에서 고르거나 메인 창을 여세요. 메인 창을 열면 맥에도 검은 Steam 창이 뜹니다.")
                        if let bottle {
                            Button("메인 창 열기") { library.openSteamMainWindow(bottle); refreshNow += 1 }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                } else if let image {
                    screen(image)
                } else {
                    message("Steam 창을 기다리는 중", detail: "Steam이 창을 만들면 여기에 보입니다.")
                }
            }
        }
    }

    private func message(_ title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.title3.bold())
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
        }
        .padding()
    }

    /// Steam 화면. 누른 곳을 화면 픽셀 좌표로 바꿔 클릭을 보낸다
    private func screen(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { location in
                            guard geo.size.width > 0, pixelSize.width > 0 else { return }
                            let scale = pixelSize.width / geo.size.width
                            send { try await $0.click(x: location.x * scale, y: location.y * scale) }
                        }
                }
            }
            .padding(8)
    }

    // MARK: 아래

    private var inputBar: some View {
        HStack(spacing: 6) {
            Group {
                if showText {
                    TextField("보낼 글자", text: $text)
                } else {
                    SecureField("보낼 글자", text: $text)
                }
            }
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 320)
            .onSubmit(sendText)
            Toggle("보이기", isOn: $showText).toggleStyle(.checkbox)
            Button("입력", action: sendText).disabled(text.isEmpty)
            Divider().frame(height: 18)
            ForEach([SteamViewer.Key.tab, .enter, .backspace, .escape], id: \.self) { key in
                Button(label(key)) { send { try await $0.press(key) } }
            }
            Spacer()
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let bottle {
                Toggle("Steam을 창 없이 켜기 (-silent)", isOn: Binding(
                    get: { library.isSteamSilent(bottle) },
                    set: { library.setSteamSilent(bottle, enabled: $0) }
                ))
                Toggle("Steam을 켤 때 창 보기 허용 (-cef-enable-debugging)", isOn: Binding(
                    get: { library.isSteamViewerEnabled(bottle) },
                    set: { library.setSteamViewer(bottle, enabled: $0) }
                ))
            }
            Text("창 없이 켜면 저장된 로그인으로 메인 창 없이 켜지고, 로그인이 필요할 때만 로그인 창이 뜹니다. 창 안을 눌러 칸을 고른 뒤 아래 칸에 쓰고 '입력'. 글자는 Steam에만 보내고 저장하지 않습니다. QR 로그인은 휴대폰 Steam 앱으로 화면의 QR을 찍으면 됩니다. 창 보기를 허용하면 Steam이 켜져 있는 동안 127.0.0.1:\(SteamViewer.port)이 열려 이 맥의 다른 프로그램도 Steam을 조작할 수 있습니다. 끄면 다음에 Steam을 켤 때부터 닫힙니다.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func label(_ key: SteamViewer.Key) -> String {
        switch key {
        case .tab: return "Tab"
        case .enter: return "Enter"
        case .backspace: return "⌫"
        case .escape: return "Esc"
        default: return key.rawValue
        }
    }

    // MARK: 동작

    private func sendText() {
        let value = text
        text = ""
        guard !value.isEmpty else { return }
        send { try await $0.insertText(value) }
    }

    private func send(_ action: @escaping @Sendable (CDPSession) async throws -> Void) {
        guard let session else { return }
        Task {
            do {
                try await action(session)
            } catch {
                closeSession()
            }
            refreshNow += 1
        }
    }

    private func closeSession() {
        if let session { Task { await session.close() } }
        session = nil
    }

    private func pollLoop() async {
        closeSession()
        image = nil
        phase = .checking
        var lastStatusCheck = Date.distantPast
        var lastRefreshRequest = refreshNow
        while !Task.isCancelled {
            guard let bottle else { return }
            if Date().timeIntervalSince(lastStatusCheck) > 3 {
                lastStatusCheck = Date()
                let client = library.steamClient(bottle)
                loginStatus = await Task.detached { client.status().description }.value
            }
            await refresh(bottle)
            // 1초마다, 클릭·입력 뒤에는 바로 다시 찍는다
            for _ in 0..<10 {
                if Task.isCancelled || refreshNow != lastRefreshRequest { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            lastRefreshRequest = refreshNow
        }
        closeSession()
    }

    private func refresh(_ bottle: String) async {
        do {
            guard let list = try await SteamViewer.pages() else {
                closeSession()
                image = nil
                let client = library.steamClient(bottle)
                let running = await Task.detached { client.isRunning() }.value
                phase = running ? .withoutViewer : .off
                return
            }
            pages = SteamViewer.viewable(list)
            if selectedPage == nil || !pages.contains(where: { $0.id == selectedPage }) {
                selectedPage = pages.first?.id
            }
            phase = .connected
            guard let page = pages.first(where: { $0.id == selectedPage }), let url = page.socketURL else {
                image = nil
                return
            }
            if let current = session, await current.url != url || current.isClosed {
                closeSession()
            }
            if session == nil { session = CDPSession(url: url) }
            guard let session else { return }
            let png: Data
            do {
                png = try await session.screenshot()
            } catch is CDPSession.Timeout {
                // 닫히거나 숨은 창은 답하지 않는다. 연결은 두고 다음 차례에 다시 본다
                windowHidden = true
                image = nil
                return
            }
            windowHidden = false
            if let rep = NSBitmapImageRep(data: png) {
                pixelSize = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
                let picture = NSImage(size: pixelSize)
                picture.addRepresentation(rep)
                image = picture
            }
        } catch {
            closeSession()
            if let error = error as? TequilaError {
                phase = .failed(error.message)
            }
            // 연결이 잠깐 끊긴 것(페이지가 바뀜 등)은 다음 차례에 다시 붙는다
        }
    }
}
