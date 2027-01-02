import AppKit
import SwiftUI
import TequilaKit

/// Windows 화면: 바탕화면·작업 표시줄·시작 메뉴가 있는 창 하나에 Steam 창들과 게임을 모아 보여 줌
///
/// Wine에서 검게 나오는 Steam 창은 CEF 원격 디버깅으로 실시간 화면을 받아 이 안에 창으로 그림 (`SteamDesktop`).
/// 게임 화면은 Wine이 직접 그리므로 따로 맥 창으로 뜸. Steam 연결(`steam`)은 창의 뿌리(MainView)가 붙잡고 돌림
/// 게임·보틀 관리는 이 안에 뜨는 Tequila 창(`ManagerWindowFrame`)임
/// STOVE 같은 다른 클라이언트는 숨긴 맥 창을 캡처해 Wine 창 자리 그대로 그림 (`ClientDesktop`)
struct WindowsDesktopView: View {
    /// 겹쳐 그리는 창 무리. 누른 무리가 맨 앞으로 옴
    enum Layer { case steam, clients, manager }

    static let taskbarHeight: CGFloat = 48

    @Environment(Library.self) private var library
    let steam: SteamDesktop
    let clients: ClientDesktop
    @State private var startMenu = false
    @State private var confirmRestart = false
    @State private var selectedIcon: String?
    /// 뒤에서 앞 순서
    @State private var layers: [Layer] = [.steam, .clients, .manager]
    /// Tequila 창이 맨 앞인가
    private var managerFront: Bool { layers.last == .manager }

    /// 보이는 창이 있는 무리 중 맨 앞 (숨은 Steam 창이나 닫힌 Tequila 창은 세지 않음)
    private var frontLayer: Layer? {
        layers.last { layer in
            switch layer {
            case .steam: steam.topLevel.contains { !$0.minimized && !$0.hidden }
            case .clients: clients.windows.contains { $0.isMain && !$0.minimized }
            case .manager: library.managerOpen && !library.managerMinimized
            }
        }
    }

    private func raise(_ layer: Layer) {
        guard layers.last != layer else { return }
        layers.removeAll { $0 == layer }
        layers.append(layer)
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Wallpaper()
                        .onTapGesture { startMenu = false; selectedIcon = nil }
                    DesktopIcons(steam: steam, selected: $selectedIcon, rows: max(1, Int((geo.size.height - 16) / 100)),
                                 openSteam: openSteam, openTequila: openTequila, openClient: openClient)
                        .padding(8)
                    stateCard
                        .frame(width: geo.size.width, height: geo.size.height)
                    ForEach(layers, id: \.self) { layer in
                        switch layer {
                        case .steam:
                            ForEach(steam.topLevel.filter { !$0.minimized && !$0.hidden }) { window in
                                SteamWindowFrame(window: window, desktop: steam, bounds: geo.size)
                            }
                        case .clients:
                            ForEach(clients.windows.filter { !$0.minimized }) { window in
                                ClientWindowView(window: window) { clients.focus(window) }
                            }
                        case .manager:
                            managerWindow(bounds: geo.size)
                        }
                    }
                    DesktopNotices()
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomTrailing)
                    if startMenu {
                        Color.black.opacity(0.001)
                            .onTapGesture { startMenu = false }
                        StartMenu(steam: steam, close: { startMenu = false }, openSteam: openSteam, openTequila: openTequila,
                                  restartSteam: { confirmRestart = true })
                            .frame(width: min(560, geo.size.width - 24), height: min(600, geo.size.height - 24))
                            // 작업 표시줄 아이콘이 가운데라 시작 메뉴도 가운데 위로
                            .offset(x: (geo.size.width - min(560, geo.size.width - 24)) / 2,
                                    y: max(12, geo.size.height - min(600, geo.size.height - 24) - 12))
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                // 바탕화면보다 큰 창이 있으면 ZStack이 그만큼 커짐: 크기를 묶고 잘라야 작업 표시줄 뒤로 비치지 않음
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .clipped()
                .contentShape(Rectangle())
                .onAppear { clients.bounds = geo.size }
                .onChange(of: geo.size) { _, size in clients.bounds = size }
            }
            Taskbar(steam: steam, clients: clients, startMenu: $startMenu, front: frontLayer,
                    openSteam: openSteam, openTequila: openTequila)
                .frame(height: Self.taskbarHeight)
        }
        .animation(.easeOut(duration: 0.15), value: startMenu)
        .onChange(of: library.managerRaises) { raise(.manager) }
        // Steam 창을 누르거나 Steam이 스스로 창을 앞으로 하면 그 무리가 맨 앞으로
        .onChange(of: steam.focusSerial) { raise(.steam) }
        .onChange(of: steam.raiseRequests) { raise(.steam) }
        .onChange(of: clients.focusSerial) { raise(.clients) }
        .preferredColorScheme(.dark)
        .confirmationDialog(L("Steam을 끄고 창 보기를 켠 채로 다시 켤까요?"), isPresented: $confirmRestart) {
            Button(L("Steam 다시 켜기")) {
                guard let bottle = steam.bottle else { return }
                library.setSteamViewer(bottle, enabled: true)
                library.restartSteam(bottle)
            }
        } message: {
            Text(L("Windows 화면에 Steam을 보이려면 Steam을 원격 디버깅을 켠 채로 켜야 합니다. Steam에 정상 종료를 요청하고, 꺼지면 바로 다시 켭니다. 로그인은 보통 자동으로 다시 됩니다."))
        }
    }

    /// Steam 아이콘·시작 메뉴의 Steam: 창이 있으면 앞으로, 없으면 메인 창을 열거나 Steam을 켬
    private func openSteam() {
        startMenu = false
        guard let bottle = steam.bottle else { return }
        switch steam.phase {
        case .connected:
            if let main = steam.windows.first(where: { $0.title == "Steam" && !$0.hidden }) {
                steam.focus(main)
            } else {
                library.openSteamMainWindow(bottle)
            }
        case .off:
            library.checkingRecipes(in: bottle) {
                library.setSteamViewer(bottle, enabled: true)
                library.startSteam(bottle)
            }
        case .withoutViewer:
            confirmRestart = true
        default:
            break
        }
    }

    /// 클라이언트 아이콘: 창이 있으면 앞으로, 없으면 켬 (이미 켜져 있으면 클라이언트가 스스로 창을 다시 띄움)
    private func openClient(_ client: ClientApp, bottle: String) {
        startMenu = false
        if let window = clients.primaries.last(where: { $0.client == client }) {
            clients.focus(window)
        } else {
            library.checkingRecipes(in: bottle) { library.openClient(client, bottle: bottle) }
        }
    }

    /// Tequila 아이콘·시작 메뉴의 Tequila: 게임·보틀 관리 창을 열어 앞으로
    private func openTequila() {
        startMenu = false
        library.showManager()
    }

    @ViewBuilder private func managerWindow(bounds: CGSize) -> some View {
        if library.managerOpen && !library.managerMinimized {
            ManagerWindowFrame(bounds: bounds, focused: managerFront) { raise(.manager) }
        }
    }

    /// Steam이 화면에 없을 때 바탕화면 가운데 띄우는 안내
    @ViewBuilder private var stateCard: some View {
        let restarting = steam.bottle.map { library.steamRestarting.contains($0) } ?? false
        if clients.needsPermission {
            DesktopCard(title: L("화면 기록 권한이 필요합니다"),
                        detail: L("STOVE 같은 클라이언트 창을 Windows 화면 안에 보이려면 Tequila가 그 창 화면을 받아야 합니다. 시스템 설정 › 개인정보 보호 및 보안 › 화면 및 시스템 오디오 녹음의 위쪽 목록(아래쪽 \u{2018}시스템 오디오만 녹음\u{2019}이 아님)에서 Tequila를 켠 뒤 Tequila를 다시 여세요. 이미 켜져 있으면 −로 지우고 +로 다시 추가하세요.")) {
                Button(L("시스템 설정 열기")) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        } else if restarting {
            DesktopCard(title: L("Steam을 다시 켜는 중…"), detail: L("꺼지기를 기다린 뒤 창 보기를 켠 채로 켭니다."), progress: true)
        } else {
            switch steam.phase {
            case .checking:
                EmptyView()
            case .noSteam:
                let task = library.busy[library.steamInstallBottle]
                if let task, !task.finished {
                    DesktopCard(title: task.title, detail: task.lines.last ?? L("준비 중"), progress: true) {
                        if let fraction = task.fraction { ProgressView(value: fraction).frame(width: 280) }
                    }
                } else {
                    DesktopCard(title: L("Steam(윈도우)이 아직 없습니다"),
                                detail: task?.failure.map { L("설치하지 못했습니다: \($0)") }
                                    ?? L("\(library.steamInstallBottle) 보틀에 Valve의 SteamSetup.exe로 윈도우용 Steam을 설치합니다. 보틀이 없으면 DXVK로 새로 만듭니다. 설치 뒤 Steam이 켜지면 여기에 로그인 창이 뜹니다.")) {
                        HStack {
                            Button(L("Steam 설치")) {
                                library.dismissTask(library.steamInstallBottle)
                                library.installSteam()
                            }
                            .buttonStyle(.borderedProminent)
                            Button(L("Tequila 열기"), action: openTequila)
                        }
                    }
                }
            case .off:
                DesktopCard(title: L("Steam이 꺼져 있습니다"), detail: L("Steam을 켜면 로그인 창이나 라이브러리가 여기에 창으로 뜹니다.")) {
                    Button(L("Steam 켜기"), action: openSteam).buttonStyle(.borderedProminent)
                }
            case .withoutViewer:
                let gameRunning = steam.bottle.map(library.isSteamGameRunning) ?? false
                DesktopCard(title: L("Steam이 창 보기 없이 켜져 있습니다"),
                            detail: gameRunning ? L("이 보틀에서 게임이 실행 중입니다. 게임을 끈 뒤 Steam을 다시 켜세요.")
                                : L("Steam을 원격 디버깅을 켠 채로 다시 켜야 화면이 보입니다.")) {
                    Button(L("Steam 다시 켜기…")) { confirmRestart = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(gameRunning)
                }
            case .updating(let update):
                DesktopCard(title: L("Steam을 업데이트하는 중"), detail: update.message, progress: update.fraction == nil) {
                    if let fraction = update.fraction {
                        ProgressView(value: fraction).frame(width: 280)
                        Text("\(Int(fraction * 100))%").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            case .failed(let message):
                DesktopCard(title: L("Steam 화면을 가져오지 못했습니다"), detail: message)
            case .connected:
                if !steam.topLevel.contains(where: { !$0.hidden && !$0.minimized }) {
                    DesktopCard(title: L("Steam이 창 없이 켜져 있습니다"), detail: L("작업 표시줄의 Steam이나 바탕화면의 Steam 아이콘으로 창을 엽니다.")) {
                        Button(L("Steam 열기"), action: openSteam).buttonStyle(.borderedProminent)
                    }
                }
            }
        }
    }
}

// MARK: - 바탕화면

/// 바탕화면 그림 (새벽빛 그러데이션)
private struct Wallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.11, blue: 0.24), Color(red: 0.02, green: 0.30, blue: 0.42)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(red: 0.30, green: 0.75, blue: 0.85).opacity(0.55), .clear],
                           center: UnitPoint(x: 0.72, y: 0.62), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Color(red: 0.95, green: 0.65, blue: 0.35).opacity(0.25), .clear],
                           center: UnitPoint(x: 0.25, y: 0.95), startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

/// 바탕화면 아이콘: Steam, Tequila, 등록된 게임. 두 번 누르면 열기
private struct DesktopIcons: View {
    @Environment(Library.self) private var library
    let steam: SteamDesktop
    @Binding var selected: String?
    let rows: Int
    let openSteam: () -> Void
    let openTequila: () -> Void
    let openClient: (ClientApp, String) -> Void

    var body: some View {
        LazyHGrid(rows: Array(repeating: GridItem(.fixed(92), spacing: 8), count: rows), alignment: .top, spacing: 8) {
            if steam.bottle != nil {
                icon("steam", title: "Steam", action: openSteam) { SymbolIcon(symbol: "cloud.fill", tint: .blue, size: 46) }
            }
            icon("tequila", title: "Tequila", action: openTequila) { AppIconImage(size: 46) }
            ForEach(library.installedClients) { entry in
                icon(entry.id, title: entry.title, action: { openClient(entry.client, entry.bottle) }) {
                    SymbolIcon(symbol: "flame.fill", tint: .orange, size: 46)
                }
            }
            ForEach(library.desktopGames, id: \.id) { game in
                icon(game.id, title: game.displayTitle, action: { library.play(game) }) { GameIconView(game: game, size: 46) }
            }
        }
    }

    private func icon(_ id: String, title: String, action: @escaping () -> Void, @ViewBuilder image: () -> some View) -> some View {
        VStack(spacing: 4) {
            image()
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.8), radius: 1.5, y: 1)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(width: 84, height: 88, alignment: .top)
        .padding(.top, 4)
        .background(selected == id ? Color.white.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { selected = id; action() }
        .onTapGesture { selected = id }
        .help(title)
    }
}

/// 바탕화면 가운데 안내 카드
private struct DesktopCard<Actions: View>: View {
    let title: String
    let detail: String
    var progress = false
    @ViewBuilder var actions: () -> Actions

    init(title: String, detail: String, progress: Bool = false, @ViewBuilder actions: @escaping () -> Actions = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.progress = progress
        self.actions = actions
    }

    var body: some View {
        VStack(spacing: 12) {
            if progress { ProgressView() }
            Text(title).font(.title3.bold())
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center)
            actions()
        }
        .padding(24)
        .frame(maxWidth: 440)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 24, y: 8)
    }
}

// MARK: - Steam 창

/// Steam 창 하나: 제목 막대(끌어서 옮기기, 최소화·최대화·숨기기), 화면, 오른쪽 아래 크기 조절
private struct SteamWindowFrame: View {
    @Environment(Library.self) private var library
    let window: SteamWindow
    let desktop: SteamDesktop
    let bounds: CGSize
    @State private var dragStart: CGPoint?
    @State private var resizeStart: CGSize?

    private static let titleHeight: CGFloat = 32

    /// 화면 크기 (제목 막대 빼고)
    private var screenSize: CGSize {
        let available = CGSize(width: bounds.width, height: bounds.height - Self.titleHeight)
        if window.maximized { return available }
        if window.size != .zero { return window.size }
        // 처음: 페이지 크기 그대로, 바탕화면보다 크면 줄여서
        let page = window.pageSize == .zero ? CGSize(width: 1100, height: 700) : window.pageSize
        let limit = CGRect(origin: .zero, size: CGSize(width: available.width * 0.9, height: available.height * 0.9))
        if page.width <= limit.width, page.height <= limit.height { return page }
        return SteamScreen.fittedRect(content: page, in: limit).size
    }

    private var origin: CGPoint { window.maximized ? .zero : window.origin }
    private var focused: Bool { desktop.focusedID == window.id }

    var body: some View {
        let size = screenSize
        VStack(spacing: 0) {
            // 제목 막대의 Spacer가 바탕화면 너비만큼 늘지 않게 화면 너비로 묶음
            titleBar.frame(width: size.width)
            ZStack(alignment: .bottom) {
                SteamScreenView(window: window) { desktop.focus(window) }
                    .overlay(alignment: .topLeading) { childPages(in: size) }
                if let marked = composing {
                    Text(marked)
                        .font(.title3)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 6))
                        .padding(.bottom, 16)
                }
            }
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .bottomTrailing) { if !window.maximized { resizeHandle } }
        }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: window.maximized ? 0 : 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: window.maximized ? 0 : 8, style: .continuous)
                .strokeBorder(focused ? Color.accentColor.opacity(0.7) : Color.white.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(focused ? 0.55 : 0.3), radius: focused ? 28 : 12, y: 8)
        .offset(x: origin.x, y: origin.y)
        .onChange(of: window.pageSize) { _, page in
            // 첫 화면을 받으면 그 크기로 고정함 (이후 Steam 창 크기가 바뀌면 비율만 맞춤)
            guard page != .zero else { return }
            if window.size == .zero {
                window.size = screenSize
            } else {
                window.size = CGSize(width: window.size.width, height: window.size.width * page.height / page.width)
            }
        }
    }

    /// 조합 중인 글자 (이 창이나 안에 겹친 페이지의)
    private var composing: String? {
        ([window] + desktop.children(of: window)).map(\.markedText).first { !$0.isEmpty }
    }

    /// 메인 창 안에 겹쳐 놓인 페이지(상점·커뮤니티 등)를 Steam에서와 같은 자리에 그림. 입력도 그 페이지로 바로 감
    @ViewBuilder private func childPages(in size: CGSize) -> some View {
        if let parentRect = window.screenRect, window.pageSize.width > 0 {
            let fitted = SteamScreen.fittedRect(content: window.pageSize, in: CGRect(origin: .zero, size: size))
            let scale = fitted.width / window.pageSize.width
            ForEach(desktop.children(of: window).filter { !$0.hidden && $0.image != nil }) { child in
                if let rect = child.screenRect {
                    SteamScreenView(window: child) { desktop.focus(window) }
                        .frame(width: rect.width * scale, height: rect.height * scale)
                        .offset(x: fitted.minX + (rect.minX - parentRect.minX) * scale,
                                y: fitted.minY + (rect.minY - parentRect.minY) * scale)
                }
            }
        }
    }

    private var titleBar: some View {
        HStack(spacing: 8) {
            Image(systemName: window.title == "Steam" ? "cloud.fill" : "macwindow")
                .foregroundStyle(.blue)
            Text(window.title).font(.system(size: 12)).lineLimit(1)
            Spacer(minLength: 8)
            titleButton("minus", help: L("최소화")) { window.minimized = true }
            titleButton(window.maximized ? "square.on.square" : "square", help: window.maximized ? L("이전 크기로") : L("최대화")) {
                window.maximized.toggle()
                desktop.focus(window)
            }
            titleButton("xmark", help: L("창 숨기기 (Steam은 계속 켜져 있습니다)"), destructive: true) { window.minimized = true }
        }
        .padding(.leading, 10)
        .frame(height: Self.titleHeight)
        .background(focused ? Color(white: 0.17) : Color(white: 0.12))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { value in
                    guard !window.maximized else { return }
                    if dragStart == nil { dragStart = window.origin; desktop.focus(window) }
                    guard let start = dragStart else { return }
                    // 제목 막대가 바탕화면 밖으로 나가지 않게
                    let x = min(max(start.x + value.translation.width, -screenSize.width + 120), bounds.width - 120)
                    let y = min(max(start.y + value.translation.height, 0), bounds.height - Self.titleHeight)
                    window.origin = CGPoint(x: x, y: y)
                }
                .onEnded { _ in dragStart = nil }
        )
        .onTapGesture(count: 2) { window.maximized.toggle(); desktop.focus(window) }
        .onTapGesture { desktop.focus(window) }
    }

    private func titleButton(_ symbol: String, help: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        TitleButton(symbol: symbol, destructive: destructive, action: action).help(help)
    }

    private var resizeHandle: some View {
        Image(systemName: "arrow.down.right.and.arrow.up.left")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white.opacity(0.5))
            .frame(width: 18, height: 18)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 4))
            .padding(3)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if resizeStart == nil { resizeStart = screenSize; desktop.focus(window) }
                        guard let start = resizeStart else { return }
                        // 비율은 Steam 화면 그대로
                        let ratio = window.pageSize == .zero ? start.height / start.width : window.pageSize.height / window.pageSize.width
                        let width = max(360, start.width + value.translation.width)
                        window.size = CGSize(width: width, height: width * ratio)
                    }
                    .onEnded { _ in resizeStart = nil }
            )
            .help(L("크기 조절"))
    }
}

private struct TitleButton: View {
    let symbol: String
    var destructive = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .frame(width: 44, height: 32)
                .background(hover ? (destructive ? Color.red : Color.white.opacity(0.1)) : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Tequila 창 (게임·보틀 관리)

/// Windows 화면 안의 Tequila 창: 제목 막대(끌어서 옮기기, 추가 메뉴, 최소화·최대화·닫기), 관리 화면, 오른쪽 아래 크기 조절
private struct ManagerWindowFrame: View {
    @Environment(Library.self) private var library
    let bounds: CGSize
    let focused: Bool
    let activate: () -> Void
    @State private var origin = CGPoint(x: 140, y: 24)
    @State private var size = CGSize.zero
    @State private var maximized = false
    @State private var dragStart: CGPoint?
    @State private var resizeStart: CGSize?

    private static let titleHeight: CGFloat = 36
    private static let minimum = CGSize(width: 760, height: 460)

    /// 내용 크기 (제목 막대 빼고)
    private var contentSize: CGSize {
        let available = CGSize(width: bounds.width, height: bounds.height - Self.titleHeight)
        if maximized { return available }
        let wanted = size == .zero ? CGSize(width: 1080, height: 700) : size
        return CGSize(width: min(wanted.width, max(Self.minimum.width, available.width - 20)),
                      height: min(wanted.height, max(Self.minimum.height, available.height - 20)))
    }

    var body: some View {
        @Bindable var library = library
        let content = contentSize
        let place = self.place
        VStack(spacing: 0) {
            titleBar.frame(width: content.width)
            ContentView(selection: $library.managerSelection)
                .frame(width: content.width, height: content.height)
                .background(Color(white: 0.11))
                .overlay(alignment: .bottomTrailing) { if !maximized { resizeHandle } }
        }
        .clipShape(RoundedRectangle(cornerRadius: maximized ? 0 : 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: maximized ? 0 : 8, style: .continuous)
                .strokeBorder(focused ? Color.accentColor.opacity(0.7) : Color.white.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(focused ? 0.55 : 0.3), radius: focused ? 28 : 12, y: 8)
        .simultaneousGesture(TapGesture().onEnded { activate() })
        .offset(x: place.x, y: place.y)
    }

    /// 그릴 자리: 창 전체가 바탕화면 안에 들도록 (바탕화면이 작아지면 따라 들어옴)
    private var place: CGPoint {
        if maximized { return .zero }
        let content = contentSize
        return CGPoint(x: min(max(origin.x, 0), max(0, bounds.width - content.width)),
                       y: min(max(origin.y, 0), max(0, bounds.height - content.height - Self.titleHeight)))
    }

    private var title: String {
        switch library.managerSelection {
        case .game(let id): return "Tequila: \(library.game(id)?.displayTitle ?? id)"
        case .bottle(let name): return L("Tequila: 보틀 \(name)")
        case .download(let appid): return "Tequila: \(library.downloads[appid]?.name ?? L("Steam 받기"))"
        case nil: return "Tequila"
        }
    }

    private var titleBar: some View {
        HStack(spacing: 8) {
            AppIconImage(size: 18)
            Text(title).font(.system(size: 12)).lineLimit(1)
            Spacer(minLength: 8)
            Menu {
                Button(L("게임 추가…")) { library.sheet = .addGame }
                    .disabled(library.bottles.isEmpty)
                Button(L("압축 파일로 게임 추가…")) { library.sheet = .addArchive }
                    .disabled(library.bottles.isEmpty)
                Button(L("보틀 만들기…")) { library.sheet = .createBottle }
                Button(L("Steam 게임 받기…")) { library.sheet = .steamGet }
                Button(L("윈도우에서 가져오기…")) { library.sheet = .importTransfer }
                    .disabled(library.bottles.isEmpty)
                ForEach(library.installableClients) { client in
                    Button(L("\(client.name) 설치…")) { library.askToInstall(client) }
                }
            } label: {
                Label(L("추가"), systemImage: "plus")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(L("게임 추가 / 보틀 만들기 / Steam 게임 받기 / 윈도우에서 가져오기"))
            TitleButton(symbol: "minus", action: { library.managerMinimized = true }).help(L("최소화"))
            TitleButton(symbol: maximized ? "square.on.square" : "square", action: { maximized.toggle(); activate() })
                .help(maximized ? L("이전 크기로") : L("최대화"))
            TitleButton(symbol: "xmark", destructive: true, action: { library.managerOpen = false }).help(L("닫기"))
        }
        .padding(.leading, 10)
        .frame(height: Self.titleHeight)
        .background(focused ? Color(white: 0.17) : Color(white: 0.12))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { value in
                    guard !maximized else { return }
                    if dragStart == nil { dragStart = place; activate() }
                    guard let start = dragStart else { return }
                    // 그릴 때 바탕화면 안으로 맞춤 (place)
                    origin = CGPoint(x: start.x + value.translation.width, y: start.y + value.translation.height)
                }
                .onEnded { _ in dragStart = nil }
        )
        .onTapGesture(count: 2) { maximized.toggle(); activate() }
    }

    private var resizeHandle: some View {
        Image(systemName: "arrow.down.right.and.arrow.up.left")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white.opacity(0.5))
            .frame(width: 18, height: 18)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 4))
            .padding(3)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if resizeStart == nil { resizeStart = contentSize; activate() }
                        guard let start = resizeStart else { return }
                        size = CGSize(width: max(Self.minimum.width, start.width + value.translation.width),
                                      height: max(Self.minimum.height, start.height + value.translation.height))
                    }
                    .onEnded { _ in resizeStart = nil }
            )
            .help(L("크기 조절"))
    }
}

// MARK: - 작업 표시줄

private struct Taskbar: View {
    @Environment(Library.self) private var library
    let steam: SteamDesktop
    let clients: ClientDesktop
    @Binding var startMenu: Bool
    let front: WindowsDesktopView.Layer?
    let openSteam: () -> Void
    let openTequila: () -> Void

    var body: some View {
        ZStack {
            HStack(spacing: 4) {
                TaskbarButton(active: startMenu, help: L("시작")) { startMenu.toggle() } label: {
                    Image(systemName: "wineglass.fill").font(.system(size: 18)).foregroundStyle(.cyan)
                }
                TaskbarButton(active: steam.topLevel.contains { !$0.minimized && !$0.hidden }, help: "Steam", action: openSteam) {
                    Image(systemName: "cloud.fill").font(.system(size: 18)).foregroundStyle(.blue)
                }
                TaskbarButton(active: managerVisible && managerFront, help: L("Tequila (게임·보틀 관리)")) {
                    // 맨 앞이면 내리고, 아니면 열어 앞으로
                    if managerVisible && managerFront {
                        library.managerMinimized = true
                    } else {
                        openTequila()
                    }
                } label: { AppIconImage(size: 24) }
                if !steam.topLevel.isEmpty { Divider().frame(height: 24).padding(.horizontal, 4) }
                ForEach(steam.topLevel.reversed()) { window in
                    // 맨 앞: Steam 무리가 앞이고 이 창이 Steam 창들 중 앞
                    let isFront = front == .steam && steam.focusedID == window.id && !window.minimized && !window.hidden
                    TaskbarButton(active: isFront, help: window.title) {
                        if window.hidden, let bottle = steam.bottle, window.title == "Steam" {
                            library.openSteamMainWindow(bottle)
                        } else if isFront {
                            window.minimized = true
                        } else {
                            steam.focus(window)
                        }
                    } label: {
                        Text(window.title).font(.system(size: 12)).lineLimit(1).frame(maxWidth: 140)
                            .foregroundStyle(window.hidden ? .secondary : .primary)
                    }
                }
                ForEach(clients.primaries.reversed()) { window in
                    let isFront = front == .clients && clients.isFocused(window)
                    TaskbarButton(active: isFront, help: window.displayTitle) {
                        // 맨 앞이면 내리고, 아니면 (되돌려) 앞으로
                        if isFront { window.send(ClientCapture.minimize(window: window.id)) } else { clients.focus(window) }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill").foregroundStyle(.orange)
                            Text(window.displayTitle).font(.system(size: 12)).lineLimit(1).frame(maxWidth: 140)
                                .foregroundStyle(window.minimized ? .secondary : .primary)
                        }
                    }
                }
                ForEach(runningGames, id: \.id) { game in
                    TaskbarButton(active: true, help: L("\(game.displayTitle) (실행 중: 맥 창으로 떠 있습니다)")) {} label: {
                        GameIconView(game: game, size: 24)
                    }
                    .contextMenu {
                        Button(L("\(game.displayTitle) 끝내기")) { library.stop(game.id) }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            HStack {
                Spacer()
                SteamStatusView(steam: steam)
                Clock()
            }
            .padding(.trailing, 12)
        }
        .background(.ultraThickMaterial)
        .overlay(alignment: .top) { Divider() }
    }

    private var managerVisible: Bool { library.managerOpen && !library.managerMinimized }
    private var managerFront: Bool { front == .manager }

    private var runningGames: [GameProfile] {
        library.running.keys.sorted().compactMap(library.game).filter { !SteamClient.isSteamExe($0.exe) }
    }
}

private struct TaskbarButton<Label: View>: View {
    let active: Bool
    let help: String
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            label()
                .frame(minWidth: 40, minHeight: 40)
                .padding(.horizontal, 4)
                .background(hover || active ? Color.white.opacity(active ? 0.14 : 0.08) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .bottom) {
                    if active { Capsule().fill(Color.accentColor).frame(width: 16, height: 3).padding(.bottom, 1) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct SteamStatusView: View {
    let steam: SteamDesktop

    var body: some View {
        if steam.bottle != nil {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(text).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .help(steam.status.description)
        }
    }

    private var text: String {
        switch steam.status {
        case .ready: return L("Steam 로그인됨")
        case .loggingIn: return L("Steam 로그인 중")
        case .notRunning: return L("Steam 꺼짐")
        case .notInstalled: return L("Steam 없음")
        }
    }

    private var color: Color {
        switch steam.status {
        case .ready: return .green
        case .loggingIn: return .orange
        default: return .gray
        }
    }
}

private struct Clock: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .trailing, spacing: 0) {
                Text(context.date, format: .dateTime.hour().minute())
                Text(context.date, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
            }
            .font(.system(size: 11))
            .monospacedDigit()
        }
    }
}

// MARK: - 시작 메뉴

private struct StartMenu: View {
    @Environment(Library.self) private var library
    let steam: SteamDesktop
    let close: () -> Void
    let openSteam: () -> Void
    let openTequila: () -> Void
    let restartSteam: () -> Void
    @State private var search = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField(L("게임 검색"), text: $search)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
            Text(L("게임", en: "Games")).font(.headline)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 12) {
                    ForEach(games, id: \.id) { game in
                        Button {
                            close()
                            library.play(game)
                        } label: {
                            VStack(spacing: 6) {
                                GameIconView(game: game, size: 40)
                                Text(game.displayTitle).font(.system(size: 11)).lineLimit(2).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, minHeight: 84, alignment: .top)
                            .padding(.top, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(game.displayTitle)
                    }
                }
                if games.isEmpty {
                    Text(search.isEmpty ? L("등록된 게임이 없습니다. Tequila에서 게임을 추가하세요.") : L("찾는 게임이 없습니다"))
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 20)
                }
            }
            if let bottle = steam.bottle {
                Divider()
                Text("Steam").font(.headline)
                HStack(spacing: 8) {
                    Button(L("열기"), action: openSteam)
                    Button(L("라이브러리")) { close(); library.openSteamURL(bottle, "steam://open/games") }
                        .disabled(steam.phase != .connected)
                    Button(L("상점")) { close(); library.openSteamURL(bottle, "steam://store") }
                        .disabled(steam.phase != .connected)
                    Button(L("다시 켜기…")) { close(); restartSteam() }
                        .disabled(steam.phase == .off || library.isSteamGameRunning(bottle))
                    Button(L("끄기")) { close(); library.stopSteam(bottle) }
                        .disabled(steam.phase == .off)
                }
                .controlSize(.regular)
                if library.steamBottles.count > 1 {
                    Picker(L("보틀"), selection: Binding(get: { steam.bottle }, set: { steam.bottle = $0; steam.closeAll() })) {
                        ForEach(library.steamBottles, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                    .frame(maxWidth: 240)
                }
            }
            Divider()
            HStack {
                Button(action: openTequila) {
                    Label { Text("Tequila") } icon: { AppIconImage(size: 18) }
                }
                .buttonStyle(.plain)
                ForEach(library.installableClients) { client in
                    Button(L("\(client.name) 설치…")) { close(); library.askToInstall(client) }
                }
                Spacer()
                Text(L("게임 창은 맥 창으로 따로 뜹니다")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12)) }
        .shadow(color: .black.opacity(0.45), radius: 30, y: 10)
        .onAppear { searchFocused = true }
    }

    private var games: [GameProfile] {
        let all = library.desktopGames
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter { $0.displayTitle.localizedCaseInsensitiveContains(q) || $0.id.localizedCaseInsensitiveContains(q) }
    }
}

// MARK: - 아이콘

/// 둥근 사각형 안의 SF 기호
private struct SymbolIcon: View {
    let symbol: String
    let tint: Color
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.6)], startPoint: .top, endPoint: .bottom))
            .overlay { Image(systemName: symbol).font(.system(size: size * 0.48)).foregroundStyle(.white) }
            .frame(width: size, height: size)
    }
}

/// 이 앱의 아이콘
private struct AppIconImage: View {
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage ?? NSImage())
            .resizable()
            .frame(width: size, height: size)
    }
}
