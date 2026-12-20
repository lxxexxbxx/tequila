import AppKit
import SwiftUI
import TequilaKit

@main
struct TequilaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var library = Library()

    var body: some Scene {
        // 창은 하나만: VM 화면처럼 Windows 화면이 기본이고, 게임·보틀 관리는 같은 창 안의 다른 화면.
        // 파일 열기(Finder·open -a)가 새 창을 만들지 않고, 시트 상태(library.sheet)를 창끼리 나누지 않게
        Window("Tequila", id: "main") {
            MainView()
                .environment(library)
        }
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("게임 추가…") { library.sheet = .addGame }
                    .keyboardShortcut("n")
                    .disabled(library.bottles.isEmpty)
                Button("압축 파일로 게임 추가…") { library.sheet = .addArchive }
                    .keyboardShortcut("o")
                    .disabled(library.bottles.isEmpty)
                Button("보틀 만들기…") { library.sheet = .createBottle }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Steam 게임 받기…") { library.sheet = .steamGet }
                    .keyboardShortcut("n", modifiers: [.command, .option])
                Button("윈도우에서 가져오기…") { library.sheet = .importTransfer }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(library.bottles.isEmpty)
                Divider()
                Button("처음 설정…") { library.sheet = .firstRun }
                Button("새로 고침") { library.reload() }
                    .keyboardShortcut("r")
            }
            CommandGroup(before: .toolbar) {
                Button("Windows 화면") { library.mode = .windows }
                    .keyboardShortcut("1")
                Button("게임·보틀 관리") { library.mode = .library }
                    .keyboardShortcut("2")
                Divider()
            }
        }
        Settings {
            ComponentsView().environment(library)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // swift build로 만든 실행 파일을 바로 띄워도 Dock·메뉴가 있는 일반 앱으로 뜨게 한다
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Finder의 "다음으로 열기 > Tequila"나 `open -a Tequila 파일`로 받은 압축 파일·exe.
    /// 창이 아직 없을 수 있어 모아 두었다가 ContentView가 가져간다
    nonisolated(unsafe) static var openedFiles: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        Self.openedFiles += urls
        NotificationCenter.default.post(name: .tequilaOpenFiles, object: nil)
    }
}

extension Notification.Name {
    static let tequilaOpenFiles = Notification.Name("tequilaOpenFiles")
}

enum SidebarItem: Hashable {
    case game(String)
    case bottle(String)
    case download(Int)
}

/// 창의 뿌리: Windows 화면과 게임·보틀 관리를 오가고, 두 화면이 함께 쓰는 시트·알림·파일 열기를 맡는다.
/// Steam 화면(`SteamDesktop`)은 여기서 붙잡고 있어 관리 화면에 다녀와도 Steam 연결과 숨긴 Steam 창이 그대로다
struct MainView: View {
    @Environment(Library.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: SidebarItem?
    @State private var steam = SteamDesktop()

    var body: some View {
        @Bindable var library = library
        Group {
            switch library.mode {
            case .windows: WindowsDesktopView(steam: steam)
            case .library: ContentView(selection: $selection).frame(minWidth: 860, minHeight: 540)
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .task { await steam.run(library: library) }
        .onChange(of: library.steamViewerBottle) { _, bottle in if let bottle { steam.bottle = bottle } }
        // Steam이 스스로 앞으로 나오려 하면(새 창, Dock 아이콘) Windows 화면을 보인다
        .onChange(of: steam.raiseRequests) { library.mode = .windows }
        .sheet(item: $library.sheet) { sheet in
            switch sheet {
            case .addGame: AddGameSheet { added in show(.game(added.id)) }
            case .createBottle: CreateBottleSheet { name in show(.bottle(name)) }
            case .steamGet: SteamGetSheet { appid in show(.download(appid)) }
            case .addArchive: ArchiveSheet { added in show(.game(added.id)) }
            case .importTransfer: ImportSheet()
            case .firstRun: FirstRunSheet { name in show(.bottle(name)) }
            }
        }
        .alert("tequila", isPresented: Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(library.errorMessage ?? "")
        }
        .dropDestination(for: URL.self) { urls, _ in
            // 압축 파일은 풀어서 추가, exe는 게임 추가. 시트가 열려 있거나 보틀이 없으면 받지 않는다
            guard library.sheet == nil, !library.bottles.isEmpty else { return false }
            return library.handleDrop(urls)
        }
        .onChange(of: scenePhase) { _, phase in
            // 터미널에서 CLI로 바꾼 내용도 앱으로 돌아오면 반영한다
            if phase == .active { library.reload() }
        }
        .onAppear {
            if selection == nil, let first = library.games.first { selection = .game(first.id) }
            takeOpenedFiles()
        }
        .task {
            // 런타임이나 보틀이 없으면(새 기기) 처음 설정을 띄운다. onAppear에서 바로 띄우면 창이 화면에 오르기 전이라 시트가 무시된다
            try? await Task.sleep(for: .milliseconds(400))
            if library.sheet == nil, library.runtimes.isEmpty || library.bottles.isEmpty {
                library.sheet = .firstRun
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tequilaOpenFiles)) { _ in takeOpenedFiles() }
    }

    /// 시트에서 만든 게임·보틀·받기를 관리 화면에서 보인다
    private func show(_ item: SidebarItem) {
        selection = item
        library.mode = .library
    }

    private func takeOpenedFiles() {
        guard !AppDelegate.openedFiles.isEmpty, library.sheet == nil else { return }
        let urls = AppDelegate.openedFiles
        AppDelegate.openedFiles = []
        if library.bottles.isEmpty {
            library.errorMessage = "보틀이 없습니다. 보틀을 먼저 만드세요 (⇧⌘N)"
        } else if !library.handleDrop(urls) {
            library.errorMessage = "압축 파일, exe, 전송 폴더가 아닙니다: \(urls[0].lastPathComponent)"
        }
    }
}

struct ContentView: View {
    @Environment(Library.self) private var library
    @Binding var selection: SidebarItem?
    @State private var search = ""

    var body: some View {
        @Bindable var library = library
        NavigationSplitView {
            List(selection: $selection) {
                Section("게임") {
                    ForEach(filteredGames, id: \.id) { game in
                        GameRow(game: game, running: library.running[game.id] != nil)
                            .tag(SidebarItem.game(game.id))
                    }
                }
                if !library.downloads.isEmpty {
                    Section("Steam 받기") {
                        ForEach(library.downloads.values.sorted { $0.appid < $1.appid }) { d in
                            Label {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(d.name).lineLimit(1)
                                    Text(d.statusText).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: d.running ? "arrow.down.circle" : (d.result != nil ? "checkmark.circle" : "exclamationmark.circle"))
                            }
                            .tag(SidebarItem.download(d.appid))
                        }
                    }
                }
                Section("보틀") {
                    ForEach(library.bottles, id: \.name) { bottle in
                        Label(bottle.name, systemImage: library.isBusy(bottle.name) ? "hourglass" : "shippingbox")
                            .badge(library.games(in: bottle.name).count)
                            .tag(SidebarItem.bottle(bottle.name))
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "게임 검색")
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button { library.mode = .windows } label: {
                        Label("Windows 화면", systemImage: "macwindow")
                    }
                    .help("Windows 화면으로 (⌘1)")
                }
                ToolbarItem {
                    Menu {
                        Button("게임 추가…") { library.sheet = .addGame }
                            .disabled(library.bottles.isEmpty)
                        Button("압축 파일로 게임 추가…") { library.sheet = .addArchive }
                            .disabled(library.bottles.isEmpty)
                        Button("보틀 만들기…") { library.sheet = .createBottle }
                        Button("Steam 게임 받기…") { library.sheet = .steamGet }
                        Button("윈도우에서 가져오기…") { library.sheet = .importTransfer }
                            .disabled(library.bottles.isEmpty)
                    } label: {
                        Label("추가", systemImage: "plus")
                    }
                    .help("게임 추가 / 보틀 만들기 / Steam 게임 받기 / 윈도우에서 가져오기")
                }
            }
        } detail: {
            switch selection {
            case .game(let id):
                if let game = library.game(id) {
                    GameDetailView(game: game).id(id)
                } else {
                    Placeholder()
                }
            case .bottle(let name):
                if let bottle = library.bottle(name) {
                    BottleDetailView(bottle: bottle).id(name)
                } else {
                    Placeholder()
                }
            case .download(let appid):
                if let download = library.downloads[appid] {
                    SteamDownloadView(download: download) { id in selection = .game(id) }
                } else {
                    Placeholder()
                }
            case nil:
                Placeholder()
            }
        }
    }

    private var filteredGames: [GameProfile] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return library.games }
        return library.games.filter { $0.displayTitle.localizedCaseInsensitiveContains(q) || $0.id.localizedCaseInsensitiveContains(q) }
    }
}

struct GameRow: View {
    let game: GameProfile
    let running: Bool

    var body: some View {
        HStack {
            GameIconView(game: game, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(game.displayTitle).lineLimit(1)
                Text(game.bottle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if running {
                Image(systemName: "play.fill").font(.caption).foregroundStyle(.green)
            }
        }
    }
}

struct Placeholder: View {
    @Environment(Library.self) private var library

    var body: some View {
        if library.runtimes.isEmpty || library.bottles.isEmpty {
            ContentUnavailableView {
                Label("처음 설정이 필요합니다", systemImage: "wineglass")
            } description: {
                Text("Wine 런타임을 받고 보틀을 만들면 게임을 추가할 수 있습니다")
            } actions: {
                Button("처음 설정…") { library.sheet = .firstRun }
            }
        } else {
            ContentUnavailableView("게임이나 보틀을 고르세요", systemImage: "wineglass",
                                   description: Text("왼쪽 목록에서 고르거나 + 로 게임 추가·보틀 만들기·Steam 게임 받기. 압축 파일이나 exe를 창에 끌어다 놓아도 됩니다"))
        }
    }
}
