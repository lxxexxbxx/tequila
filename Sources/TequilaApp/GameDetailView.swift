import SwiftUI
import TequilaKit

struct GameDetailView: View {
    @Environment(Library.self) private var library
    let game: GameProfile
    @State private var confirmRemove = false
    @State private var selectedLog: URL?

    var body: some View {
        let running = library.running[game.id]
        Form {
            Section {
                HStack(alignment: .center, spacing: 16) {
                    GameIconView(game: game, size: 56)
                        .overlay(alignment: .bottomTrailing) {
                            if running != nil {
                                Circle().fill(.green).frame(width: 14, height: 14)
                                    .overlay(Circle().stroke(.background, lineWidth: 2))
                            }
                        }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(game.displayTitle).font(.title2.bold())
                        Text(statusText(running)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if library.steamWaits[game.id] != nil {
                        ProgressView().controlSize(.small)
                        Button(L("Windows 화면에서 Steam 보기")) { library.openSteamViewer(game.bottle) }
                            .controlSize(.large)
                            .help(L("검게 나오는 Steam 창을 여기서 보고 로그인합니다"))
                        Button(L("기다리기 취소")) { library.cancelSteamWait(game.id) }
                            .controlSize(.large)
                    } else if let running {
                        Button(role: .destructive) { library.stop(game.id) } label: {
                            Label(running.stopping ? L("강제 종료") : L("종료"), systemImage: "stop.fill")
                        }
                        .controlSize(.large)
                    } else {
                        Button { library.play(game) } label: { Label(L("실행"), systemImage: "play.fill") }
                            .controlSize(.large)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.return, modifiers: .command)
                    }
                }
                .padding(.vertical, 4)
                if let finished = library.lastRun[game.id], running == nil {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(finished.exitCode == 0 ? L("정상 종료") : L("종료 코드 \(finished.exitCode)"))
                            .foregroundStyle(finished.exitCode == 0 ? Color.secondary : Color.orange)
                        ForEach(finished.notes, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }

            RecipeSection(game: game)

            Section(L("설정")) {
                LabeledContent("id", value: game.id).textSelection(.enabled)
                TitleField(game: game)
                Picker(L("보틀"), selection: binding(\.bottle)) {
                    ForEach(library.bottles, id: \.name) { b in
                        Text("\(b.name) (\(b.renderer.rawValue))").tag(b.name)
                    }
                    if library.bottle(game.bottle) == nil { Text(L("\(game.bottle) (없음)")).tag(game.bottle) }
                }
                Picker(L("실행 방식"), selection: binding(\.launcher)) {
                    Text("Wine").tag(GameLauncher.wine)
                    Text(L("맥용 NW.js")).tag(GameLauncher.nwjs)
                }
                .disabled(game.launcher == .wine && !library.canUseNWJS(game))
                .help(L("exe 옆에 nw.dll과 package.json이 있는 게임(RPG Maker MV/MZ 등)만 NW.js로 실행할 수 있습니다"))
                if game.launcher == .nwjs, !library.nwjsInstalled() {
                    HStack {
                        Text(L("맥용 NW.js가 아직 없습니다")).font(.caption).foregroundStyle(.orange)
                        Spacer()
                        if let task = library.busy[Library.nwjsTask] {
                            Text(task.failure ?? task.lines.last ?? task.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            if task.finished { Button(L("닫기")) { library.dismissTask(Library.nwjsTask) } }
                        } else {
                            Button(L("NW.js 설치")) { library.installNWJS() }
                        }
                    }
                }
                LabeledContent(L("실행 파일")) {
                    HStack {
                        Text(game.exe).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                        Button(L("바꾸기…"), action: chooseExe)
                    }
                }
                if launchedBy == nil {
                    ArgumentsField(args: game.args) { args in
                        edit { $0.args = args }
                    }
                }
                HStack {
                    if let folder = library.gameFolder(game) {
                        Button(L("게임 폴더 열기")) { library.open(folder) }
                    }
                    Spacer()
                    Button(L("등록 해제…"), role: .destructive) { confirmRemove = true }
                }
            }

            if let launchedBy {
                Section(L("게임 환경변수·DLL·실행 인자")) {
                    Text(L("\(launchedBy)에서 켜지는 게임에는 적용되지 않습니다. 보틀 설정을 쓰세요")).foregroundStyle(.secondary)
                    Button(L("보틀 설정 열기")) { library.showManager(.bottle(game.bottle)) }
                }
            } else {
                Section {
                    EnvEditor(env: game.env, recipe: recipeValues.env) { env in edit { $0.env = env } }
                } header: {
                    Text(L("게임 환경변수"))
                } footer: {
                    Text(L("보틀 환경변수보다 우선합니다.")).font(.caption).foregroundStyle(.secondary)
                }
            }
            if game.launcher == .wine, launchedBy == nil {
                Section {
                    DllEditor(overrides: game.dllOverrides, recipe: recipeValues.dll) { dlls in edit { $0.dllOverrides = dlls } }
                } header: {
                    Text(L("게임 DLL 오버라이드"))
                } footer: {
                    Text(L("보틀·렌더러 설정보다 우선합니다. 게임 폴더에 넣은 DLL(모드 등)을 쓰려면 n,b로 정하세요.")).font(.caption).foregroundStyle(.secondary)
                }
            }

            Section(L("실행 로그")) {
                let logs = library.logs(game)
                if logs.isEmpty {
                    Text(L("아직 없습니다")).foregroundStyle(.secondary)
                } else {
                    ForEach(logs.prefix(5), id: \.self) { log in
                        HStack {
                            Text(log.lastPathComponent).font(.callout.monospaced())
                            Spacer()
                            Button(L("보기")) { selectedLog = log }
                            Button("Finder") { library.reveal(log) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(L("\(game.displayTitle) 등록을 해제할까요?"), isPresented: $confirmRemove) {
            Button(L("등록 해제"), role: .destructive) { library.remove(game.id) }
        } message: {
            Text(L("게임 목록에서만 지웁니다. 게임 파일과 세이브는 그대로 둡니다."))
        }
        .sheet(item: $selectedLog) { url in LogView(url: url) }
    }

    /// Steam이나 클라이언트가 켜는 게임이면 그 이름. 게임은 그쪽 환경을 물려받아 게임별 값이 닿지 않음
    private var launchedBy: String? {
        switch library.recipeState.games[game.id]?.launch {
        case .steam: return "Steam"
        case .client(let id): return ClientApp.known.first { $0.id == id }?.name ?? id
        case .exe, nil: return nil
        }
    }

    /// 켤 때 합칠 레시피의 값. 드라이버가 아직 없으면 경로를 뺀 값만
    private var recipeValues: (env: [String: String], dll: [String: String]) {
        guard let entry = library.recipeState.games[game.id], entry.enabled, let recipe = library.recipe(entry.recipe),
              let bottle = library.bottle(game.bottle) else { return ([:], [:]) }
        let layer = try? RecipeLayer.values(of: recipe, bottle: bottle, paths: library.paths)
        return (layer?.env ?? recipe.env, DllOverrides.merge([recipe.dllOverrides]))
    }

    private func statusText(_ running: RunningGame?) -> String {
        if let waiting = library.steamWaits[game.id] { return L("Steam 로그인이 끝나면 실행합니다 · \(waiting)") }
        if let running {
            return L("실행 중 · \(running.launch.runnerDescription) · PID \(running.launch.handle.pid)")
        }
        guard let last = game.lastPlayedAt else { return L("아직 실행하지 않음") }
        return L("마지막 실행 \(last.formatted(.relative(presentation: .named)))")
    }

    /// 최신 프로필에 고쳐 저장함 (편집 도중 다른 값이 바뀌었어도 덮어쓰지 않게)
    private func edit(_ change: (inout GameProfile) -> Void) {
        guard var current = library.game(game.id) else { return }
        change(&current)
        library.update(current)
    }

    private func chooseExe() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.item]
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.gameFolder(game)
        panel.message = L("새 실행 파일(.exe, .bat, .msi)을 고르세요")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        edit { g in
            g.exe = url.path
            // NW.js 게임이 아니게 됐으면 Wine으로
            if g.launcher == .nwjs, NWJSApp.appDirectory(forExe: url.path) == nil { g.launcher = .wine }
        }
    }

    private func binding<T>(_ key: WritableKeyPath<GameProfile, T>) -> Binding<T> {
        Binding(get: { game[keyPath: key] }, set: { value in
            var changed = game
            changed[keyPath: key] = value
            library.update(changed)
        })
    }
}

/// 제목은 입력을 마칠 때(엔터·포커스 이동) 저장함
private struct TitleField: View {
    @Environment(Library.self) private var library
    let game: GameProfile
    @State private var text = ""

    var body: some View {
        TextField(L("제목"), text: $text, prompt: Text(game.id))
            .onAppear { text = game.title ?? "" }
            .onSubmit(save)
            .onDisappear(perform: save)
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let title: String? = trimmed.isEmpty ? nil : trimmed
        guard title != game.title, library.game(game.id) != nil else { return }
        var changed = game
        changed.title = title
        library.update(changed)
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { path }
}

struct LogView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(url.lastPathComponent).font(.headline)
                Spacer()
                Button(L("새로 고침")) { load() }
                Button(L("다른 앱으로 열기")) { NSWorkspace.shared.open(url) }
                Button(L("닫기")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(10)
            Divider()
            ScrollViewReader { proxy in
                ScrollView([.vertical, .horizontal]) {
                    Text(text)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                    Color.clear.frame(height: 1).id("end")
                }
                .onChange(of: text) { proxy.scrollTo("end") }
            }
        }
        .frame(minWidth: 760, minHeight: 480)
        .onAppear(perform: load)
    }

    private func load() {
        // mvk-warn 같은 반복 줄이 많아 끝부분만 읽음
        text = LogWriter.tail(of: url)
    }
}
