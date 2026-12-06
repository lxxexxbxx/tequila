import AppKit
import SwiftUI
import TequilaKit

@main
struct TequilaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var library = Library()

    var body: some Scene {
        WindowGroup("Tequila") {
            ContentView()
                .environment(library)
                .frame(minWidth: 860, minHeight: 540)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("게임 추가…") { library.sheet = .addGame }
                    .keyboardShortcut("n")
                    .disabled(library.bottles.isEmpty)
                Button("보틀 만들기…") { library.sheet = .createBottle }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Steam 게임 받기…") { library.sheet = .steamGet }
                    .keyboardShortcut("n", modifiers: [.command, .option])
                Divider()
                Button("새로 고침") { library.reload() }
                    .keyboardShortcut("r")
            }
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
                        Button("보틀 만들기…") { library.sheet = .createBottle }
                        Button("Steam 게임 받기…") { library.sheet = .steamGet }
                    } label: {
                        Label("추가", systemImage: "plus")
                    }
                    .help("게임 추가 / 보틀 만들기 / Steam 게임 받기")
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
            }
        }
        .alert("tequila", isPresented: Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(library.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            // 터미널에서 CLI로 바꾼 내용도 앱으로 돌아오면 반영한다
            if phase == .active { library.reload() }
        }
        .onAppear {
            if selection == nil, let first = library.games.first { selection = .game(first.id) }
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
            Image(systemName: game.launcher == .nwjs ? "globe" : "gamecontroller")
                .foregroundStyle(running ? Color.green : Color.secondary)
                .frame(width: 18)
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
    var body: some View {
        ContentUnavailableView("게임이나 보틀을 고르세요", systemImage: "wineglass",
                               description: Text("왼쪽 목록에서 고르거나 + 로 게임 추가·보틀 만들기·Steam 게임 받기"))
    }
}
