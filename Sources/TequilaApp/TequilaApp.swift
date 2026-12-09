import AppKit
import SwiftUI
import TequilaKit

@main
struct TequilaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var library = Library()

    var body: some Scene {
        // 창은 하나만: 파일 열기(Finder·open -a)가 새 창을 만들지 않고, 시트 상태(library.sheet)를 창끼리 나누지 않게
        Window("Tequila", id: "main") {
            ContentView()
                .environment(library)
                .frame(minWidth: 860, minHeight: 540)
        }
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
                SteamViewerMenuButton(library: library)
                Divider()
                Button("처음 설정…") { library.sheet = .firstRun }
                Button("새로 고침") { library.reload() }
                    .keyboardShortcut("r")
            }
        }
        Window("Steam 창", id: SteamViewerView.windowID) {
            SteamViewerView().environment(library)
        }
        .defaultSize(width: 1100, height: 780)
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

struct ContentView: View {
    @Environment(Library.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: SidebarItem?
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
        .sheet(item: $library.sheet) { sheet in
            switch sheet {
            case .addGame: AddGameSheet { added in selection = .game(added.id) }
            case .createBottle: CreateBottleSheet { name in selection = .bottle(name) }
            case .steamGet: SteamGetSheet { appid in selection = .download(appid) }
            case .addArchive: ArchiveSheet { added in selection = .game(added.id) }
            case .importTransfer: ImportSheet()
            case .firstRun: FirstRunSheet { name in selection = .bottle(name) }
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

/// 메뉴의 "Steam 창 보기" (openWindow는 뷰 안에서만 쓸 수 있다)
struct SteamViewerMenuButton: View {
    let library: Library
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Steam 창 보기") { library.openSteamViewer(nil, openWindow: openWindow) }
            .keyboardShortcut("s", modifiers: [.command, .option])
            .disabled(library.steamBottles.isEmpty)
    }
}
