import AppKit
import SwiftUI
import TequilaKit

@main
struct TequilaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var library = Library()

    var body: some Scene {
        // 창은 하나만: VM 화면처럼 Windows 화면뿐이고, 게임·보틀 관리는 그 안에 뜨는 Tequila 창.
        // 파일 열기(Finder·open -a)가 새 창을 만들지 않고, 시트 상태(library.sheet)를 창끼리 나누지 않게
        Window("Tequila", id: "main") {
            MainView()
                .environment(library)
        }
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(L("새 버전 확인…")) { Task { await library.checkForUpdate(asked: true) } }
            }
            CommandGroup(replacing: .newItem) {
                Button(L("게임 추가…")) { library.sheet = .addGame }
                    .keyboardShortcut("n")
                    .disabled(library.bottles.isEmpty)
                Button(L("압축 파일로 게임 추가…")) { library.sheet = .addArchive }
                    .keyboardShortcut("o")
                    .disabled(library.bottles.isEmpty)
                Button(L("보틀 만들기…")) { library.sheet = .createBottle }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button(L("Steam 게임 받기…")) { library.sheet = .steamGet }
                    .keyboardShortcut("n", modifiers: [.command, .option])
                Button(L("윈도우에서 가져오기…")) { library.sheet = .importTransfer }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(library.bottles.isEmpty)
                Divider()
                Button(L("처음 설정…")) { library.sheet = .firstRun }
                Button(L("새로 고침")) { library.reload() }
                    .keyboardShortcut("r")
            }
            CommandGroup(before: .toolbar) {
                Button(L("게임·보틀 관리 (Tequila 창)")) { library.showManager() }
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
        // swift build로 만든 실행 파일을 바로 띄워도 Dock·메뉴가 있는 일반 앱으로 뜨게 함
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Finder의 "다음으로 열기 > Tequila"나 `open -a Tequila 파일`로 받은 압축 파일·exe.
    /// 창이 아직 없을 수 있어 모아 두었다가 ContentView가 가져감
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

/// 창의 뿌리: Windows 화면 하나를 보이고, 그 안의 창들이 함께 쓰는 시트·알림·파일 열기를 맡음
/// 게임·보틀 관리는 Windows 화면 안의 Tequila 창임. Steam 화면(`SteamDesktop`)은 여기서 붙잡고 돌림
struct MainView: View {
    @Environment(Library.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @State private var steam = SteamDesktop()
    @State private var clients = ClientDesktop()

    var body: some View {
        @Bindable var library = library
        WindowsDesktopView(steam: steam, clients: clients)
        .frame(minWidth: 960, minHeight: 640)
        .task { await steam.run(library: library) }
        .task { await clients.run(library: library) }
        .task { await library.checkForUpdateDaily() }
        .task {
            // 새로 받은 게임을 바탕화면에. 창이 보이는 동안만 30초마다
            while !Task.isCancelled {
                if NSApp.occlusionState.contains(.visible) { await library.scanRecipes() }
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .background {
            // 시트 하나에 두 개를 붙이지 않음
            Color.clear.sheet(item: $library.recipeSheet) { RecipeSheetView(sheet: $0).environment(library) }
        }
        .onChange(of: library.steamViewerBottle) { _, bottle in if let bottle { steam.bottle = bottle } }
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
            Button(L("확인"), role: .cancel) {}
        } message: {
            Text(library.errorMessage ?? "")
        }
        .dropDestination(for: URL.self) { urls, _ in
            // 압축 파일은 풀어서 추가, exe는 게임 추가. 시트가 열려 있거나 보틀이 없으면 받지 않음
            guard library.sheet == nil, !library.bottles.isEmpty else { return false }
            return library.handleDrop(urls)
        }
        .onChange(of: scenePhase) { _, phase in
            // 터미널에서 CLI로 바꾼 내용도 앱으로 돌아오면 반영함
            if phase == .active {
                library.reload()
                Task { await library.scanRecipes() }
            }
        }
        .onAppear {
            if library.managerSelection == nil, let first = library.games.first { library.managerSelection = .game(first.id) }
            takeOpenedFiles()
        }
        .task {
            // 런타임이나 보틀이 없으면(새 기기) 처음 설정을 띄움. onAppear에서 바로 띄우면 창이 화면에 오르기 전이라 시트가 무시됨
            try? await Task.sleep(for: .milliseconds(400))
            if library.sheet == nil, library.runtimes.isEmpty || library.bottles.isEmpty {
                library.sheet = .firstRun
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tequilaOpenFiles)) { _ in takeOpenedFiles() }
    }

    /// 시트에서 만든 게임·보틀·받기를 Tequila 창에서 보임
    private func show(_ item: SidebarItem) {
        library.showManager(item)
    }

    private func takeOpenedFiles() {
        guard !AppDelegate.openedFiles.isEmpty, library.sheet == nil else { return }
        let urls = AppDelegate.openedFiles
        AppDelegate.openedFiles = []
        if library.bottles.isEmpty {
            library.errorMessage = L("보틀이 없습니다. 보틀을 먼저 만드세요 (⇧⌘N)")
        } else if !library.handleDrop(urls) {
            library.errorMessage = L("압축 파일, exe, 전송 폴더가 아닙니다: \(urls[0].lastPathComponent)")
        }
    }
}

/// 게임·보틀 관리 (Windows 화면 안 Tequila 창의 내용): 왼쪽 목록, 오른쪽 상세.
/// NavigationSplitView·toolbar는 앱 창 자체의 도구 막대와 제목을 바꾸므로 쓰지 않음 (추가 메뉴는 Tequila 창 제목 막대에)
struct ContentView: View {
    @Environment(Library.self) private var library
    @Binding var selection: SidebarItem?
    @State private var search = ""

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TextField(L("게임 검색"), text: $search)
                    .textFieldStyle(.roundedBorder)
                    .padding(8)
                sidebar
            }
            .frame(width: 240)
            .background(Color(white: 0.13))
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Section(L("게임", en: "Games")) {
                ForEach(filteredGames, id: \.id) { game in
                    GameRow(game: game, running: library.running[game.id] != nil)
                        .tag(SidebarItem.game(game.id))
                }
            }
            if !library.downloads.isEmpty {
                Section(L("Steam 받기")) {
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
            Section(L("보틀", en: "Bottles")) {
                ForEach(library.bottles, id: \.name) { bottle in
                    Label(bottle.name, systemImage: library.isBusy(bottle.name) ? "hourglass" : "shippingbox")
                        .badge(library.games(in: bottle.name).count)
                        .tag(SidebarItem.bottle(bottle.name))
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder private var detail: some View {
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
                Label(L("처음 설정이 필요합니다"), systemImage: "wineglass")
            } description: {
                Text(L("Wine 런타임을 받고 보틀을 만들면 게임을 추가할 수 있습니다"))
            } actions: {
                Button(L("처음 설정…")) { library.sheet = .firstRun }
            }
        } else {
            ContentUnavailableView(L("게임이나 보틀을 고르세요"), systemImage: "wineglass",
                                   description: Text(L("왼쪽 목록에서 고르거나 + 로 게임 추가·보틀 만들기·Steam 게임 받기. 압축 파일이나 exe를 창에 끌어다 놓아도 됩니다")))
        }
    }
}
