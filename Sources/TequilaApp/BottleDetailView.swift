import SwiftUI
import TequilaKit
import UniformTypeIdentifiers

/// 로케일 고르기 목록. 목록에 없는 값(예: C.UTF-8)은 그대로 하나 더 보여 준다
enum LocaleChoice {
    static let presets: [(value: String?, label: String)] = [
        (nil, "상속 (설정 안 함)"),
        ("ja_JP.UTF-8", "일본어 (ja_JP.UTF-8)"),
        ("ko_KR.UTF-8", "한국어 (ko_KR.UTF-8)"),
        ("en_US.UTF-8", "영어 (en_US.UTF-8)"),
        ("zh_CN.UTF-8", "중국어 간체 (zh_CN.UTF-8)"),
        ("zh_TW.UTF-8", "중국어 번체 (zh_TW.UTF-8)"),
    ]

    static func options(including current: String?) -> [(value: String?, label: String)] {
        if presets.contains(where: { $0.value == current }) { return presets }
        return presets + [(current, current ?? "")]
    }
}

struct BottleDetailView: View {
    @Environment(Library.self) private var library
    let bottle: BottleConfig
    @State private var usage: Int64?
    @State private var fontsEnabled: Bool?
    @State private var crashDialogShown: Bool?
    @State private var webView2: String??
    @State private var confirmReset = false
    @State private var confirmDelete = false

    var body: some View {
        let busy = library.busy[bottle.name]
        let locked = library.isBusy(bottle.name) || library.hasRunningGames(bottle.name)
        Form {
            if let busy { BusySection(bottle: bottle.name, task: busy) }

            Section("설정") {
                Picker("런타임", selection: Binding(get: { bottle.runtime }, set: { library.setRuntime(bottle.name, $0) })) {
                    Text("기본 (\(library.defaultRuntimeID ?? "없음"))").tag(String?.none)
                    ForEach(library.runtimes, id: \.id) { Text($0.id).tag(Optional($0.id)) }
                    if let r = bottle.runtime, !library.runtimes.contains(where: { $0.id == r }) {
                        Text("\(r) (설치 안 됨)").tag(Optional(r))
                    }
                }
                let flavor = library.runtimeFlavor(bottle.runtime)
                Picker("렌더러", selection: Binding(get: { bottle.renderer }, set: { library.switchRenderer(bottle.name, to: $0) })) {
                    ForEach(Renderer.choices(for: flavor, current: bottle.renderer), id: \.self) { r in
                        Text(r.isSupported(by: flavor ?? .staging) ? r.choiceLabel : "\(r.choiceLabel) — 이 런타임에서 안 됨").tag(r)
                    }
                }
                if flavor?.hasD3DMetal == true {
                    Text("GPTK 런타임(Wine 7.7 기반)입니다. WineHQ 런타임과 prefix 형식이 달라 서로 바꿀 수 없습니다.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if bottle.renderer == .dxvk, let v = bottle.dxvkVersion {
                    LabeledContent("DXVK 버전", value: v)
                    LabeledContent("Vulkan 드라이버", value: bottle.kosmicKrispVersion.map { "KosmicKrisp \($0)" } ?? "MoltenVK (런타임 내장)")
                }
                Picker("언어 (LANG)", selection: Binding(get: { bottle.locale }, set: { library.setLocale(bottle.name, $0) })) {
                    ForEach(LocaleChoice.options(including: bottle.locale), id: \.label) { Text($0.label).tag($0.value) }
                }
                Toggle(isOn: Binding(get: { fontsEnabled ?? false }, set: { on in
                    fontsEnabled = on
                    library.setJapaneseFonts(bottle.name, enabled: on)
                })) {
                    Text("일본어 폰트 치환")
                    Text("MS 고딕·명조 등을 macOS 히라기노로 바꿔 글자가 □로 나오지 않게 합니다").font(.caption)
                }
                .disabled(fontsEnabled == nil)
                Toggle(isOn: Binding(get: { bottle.mesaVersion != nil }, set: { library.setMesa(bottle.name, enabled: $0) })) {
                    Text("OpenGL을 Mesa(zink)로")
                    Text(bottle.mesaVersion.map { "Mesa \($0) — OpenGL 4.5를 Vulkan(KosmicKrisp) 위에서 돌립니다" }
                         ?? "Wine의 OpenGL은 2.1까지라 OpenGL 3.3 이상 게임이 회색 화면 뒤 꺼질 때 켭니다")
                        .font(.caption)
                }
                Toggle(isOn: Binding(get: { crashDialogShown ?? true }, set: { on in
                    crashDialogShown = on
                    library.setCrashDialog(bottle.name, shown: on)
                })) {
                    Text("크래시 대화상자")
                    Text("끄면 프로그램이 죽어도 Wine의 “프로그램 오류” 창을 띄우지 않습니다 (실행 로그에는 남음)").font(.caption)
                }
                .disabled(crashDialogShown == nil)
                LabeledContent("WebView2") {
                    switch webView2 {
                    case .none: ProgressView().controlSize(.small)
                    case .some(.some(let version)): Text(version)
                    case .some(.none):
                        Button("설치") { library.installWebView2(bottle.name) }
                            .help("STOVE 등 웹 화면을 쓰는 런처에 필요합니다. Microsoft의 설치 프로그램(약 2MB)을 받아 돌리고, 그것이 런타임 본체를 더 받습니다")
                    }
                }
                LabeledContent("디스크 사용량") {
                    if let usage {
                        Text(ByteCountFormatter.string(fromByteCount: usage, countStyle: .file))
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                LabeledContent("만든 날", value: bottle.createdAt.formatted(date: .abbreviated, time: .omitted))
            }
            .disabled(locked)

            if library.hasRunningGames(bottle.name) {
                Text("이 보틀에서 게임이 실행 중이라 설정을 바꿀 수 없습니다").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                EnvEditor(env: bottle.env) { library.setEnv(bottle.name, $0) }
            } header: {
                Text("환경변수")
            } footer: {
                Text("이 보틀의 모든 게임에 씁니다. 게임마다 다르게 하려면 게임 화면에서 정하세요.").font(.caption).foregroundStyle(.secondary)
            }
            .disabled(locked)
            Section {
                DllEditor(
                    overrides: bottle.dllOverrides, renderer: RendererOverrides.overrides(for: bottle),
                    rendererName: bottle.renderer.rawValue
                ) { library.setDllOverrides(bottle.name, $0) }
            } header: {
                Text("DLL 오버라이드")
            } footer: {
                Text("흐린 줄은 렌더러가 넣는 값입니다. 같은 DLL을 직접 정하면 그 값을 씁니다.").font(.caption).foregroundStyle(.secondary)
            }
            .disabled(locked)
            Section("게임") {
                let games = library.games(in: bottle.name)
                if games.isEmpty { Text("없음").foregroundStyle(.secondary) }
                ForEach(games, id: \.id) { game in
                    HStack {
                        Text(game.displayTitle)
                        Spacer()
                        if library.running[game.id] != nil { Text("실행 중").foregroundStyle(.green) }
                    }
                }
            }
            SavesSection(bottle: bottle.name, locked: locked)
            Section("도구") {
                HStack {
                    Button("drive_c 열기") { library.open(library.driveC(bottle.name)) }
                    Button("winecfg") { library.runTool(.winecfg, bottle: bottle.name) }
                    Button("작업 관리자") { library.runTool(.taskmgr, bottle: bottle.name) }
                    Button("레지스트리") { library.runTool(.regedit, bottle: bottle.name) }
                    Button("탐색기") { library.runTool(.explorer, bottle: bottle.name) }
                    Spacer()
                    Button("모두 종료", role: .destructive) { library.killBottle(bottle.name) }
                        .help("이 보틀의 wineserver -k")
                }
                HStack {
                    Button("터미널에서 셸 열기") { library.openTerminal(bottle.name, .shell) }
                        .help("WINEPREFIX 등 이 보틀 환경과 런타임의 wine을 PATH에 넣은 셸 (tequila shell)")
                    Button("터미널에서 cmd") { library.openTerminal(bottle.name, .cmd) }
                        .help("이 보틀의 Windows 명령 프롬프트 (tequila tool cmd)")
                    if library.steamClient(bottle.name).isInstalled {
                        Button("Windows 화면에서 Steam 보기") { library.openSteamViewer(bottle.name) }
                            .help("Wine에서 검게 나오는 윈도우용 Steam 창을 Windows 화면 안에서 보고 조작합니다")
                    }
                    Spacer()
                }
                .disabled(library.isBusy(bottle.name))
            }
            if library.steamClient(bottle.name).isInstalled {
                Section {
                    Toggle("Steam을 창 없이 켜기 (-silent)", isOn: Binding(
                        get: { library.isSteamSilent(bottle.name) },
                        set: { library.setSteamSilent(bottle.name, enabled: $0) }
                    ))
                    Toggle("Steam을 켤 때 Windows 화면에 보이기 허용 (-cef-enable-debugging)", isOn: Binding(
                        get: { library.isSteamViewerEnabled(bottle.name) },
                        set: { library.setSteamViewer(bottle.name, enabled: $0) }
                    ))
                } header: {
                    Text("윈도우용 Steam")
                } footer: {
                    Text("창 없이 켜면 저장된 로그인으로 메인 창 없이 켜지고, 로그인이 필요할 때만 로그인 창이 뜹니다. Windows 화면에 보이기를 허용하면 Steam이 켜져 있는 동안 127.0.0.1:\(SteamViewer.port)이 열려 이 맥의 다른 프로그램도 Steam을 조작할 수 있습니다. 끄면 다음에 Steam을 켤 때부터 닫힙니다.")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Section("관리") {
                HStack {
                    Button("prefix 초기화…") { confirmReset = true }
                    Spacer()
                    Button("보틀 삭제…", role: .destructive) { confirmDelete = true }
                }
                .disabled(locked)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(bottle.name)
        .task { usage = await library.diskUsage(bottle.name) }
        .task(id: library.isBusy(bottle.name)) {
            fontsEnabled = await library.japaneseFontsEnabled(bottle.name)
            crashDialogShown = await library.crashDialogShown(bottle.name)
            webView2 = .some(await library.webView2Version(bottle.name))
        }
        .confirmationDialog("\(bottle.name)의 prefix를 다시 만들까요?", isPresented: $confirmReset) {
            Button("초기화", role: .destructive) { library.resetBottle(bottle.name) }
        } message: {
            Text("prefix(drive_c에 설치한 프로그램 포함)를 휴지통으로 보내고 새로 만듭니다. 보틀 설정, ~/games의 세이브, DXVK·폰트 치환은 다시 적용됩니다.")
        }
        .confirmationDialog("\(bottle.name) 보틀을 휴지통으로 보낼까요?", isPresented: $confirmDelete) {
            let users = library.games(in: bottle.name)
            if users.isEmpty {
                Button("휴지통으로", role: .destructive) { library.deleteBottle(bottle.name, removeGames: false) }
            } else {
                Button("보틀과 게임 등록 \(users.count)개 지우기", role: .destructive) { library.deleteBottle(bottle.name, removeGames: true) }
                Button("보틀만 지우기") { library.deleteBottle(bottle.name, removeGames: false) }
            }
        } message: {
            Text("게임 파일과 ~/games/saves의 세이브는 그대로 둡니다. 같은 이름으로 다시 만들면 세이브가 연결됩니다.")
        }
    }
}

/// 진행 중이거나 실패한 보틀 작업
struct BusySection: View {
    @Environment(Library.self) private var library
    let bottle: String
    let task: BusyTask

    var body: some View {
        Section {
            HStack {
                if task.failure != nil {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                } else if task.finished {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(task.failure != nil ? "\(task.title) 실패" : (task.finished ? "\(task.title) 완료" : task.title)).bold()
                Spacer()
                if task.finished { Button("닫기") { library.dismissTask(bottle) } }
            }
            if let fraction = task.fraction {
                ProgressView(value: fraction) { Text("다운로드 \(Int(fraction * 100))%").font(.caption) }
            }
            if let failure = task.failure {
                Text(failure).foregroundStyle(.orange).textSelection(.enabled)
            }
            if !task.lines.isEmpty {
                Text(task.lines.suffix(6).joined(separator: "\n"))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(6)
                    .textSelection(.enabled)
            }
        }
    }
}

struct CreateBottleSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let onCreated: (String) -> Void

    @State private var name = ""
    @State private var runtime: String?
    @State private var locale: String? = "ja_JP.UTF-8"
    @State private var renderer: Renderer = FirstRun.suggestedRenderer()
    @State private var japaneseFonts = true
    @State private var started: String?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("보틀 만들기").font(.title3.bold()).padding([.top, .horizontal], 20)
            Form {
                TextField("이름", text: $name, prompt: Text("예: jp, unity, steam"))
                    .disabled(started != nil)
                Text("소문자, 숫자, _, - 만 (최대 32자)").font(.caption).foregroundStyle(.secondary)
                Picker("런타임", selection: $runtime) {
                    Text("기본 (\(library.defaultRuntimeID ?? "없음"))").tag(String?.none)
                    ForEach(library.runtimes, id: \.id) { Text($0.id).tag(Optional($0.id)) }
                }
                Picker("언어 (LANG)", selection: $locale) {
                    ForEach(LocaleChoice.presets, id: \.label) { Text($0.label).tag($0.value) }
                }
                Picker("렌더러", selection: $renderer) {
                    ForEach(Renderer.choices(for: library.runtimeFlavor(runtime)), id: \.self) { Text($0.choiceLabel).tag($0) }
                }
                Toggle("일본어 폰트 치환", isOn: $japaneseFonts)
                if let started, let task = library.busy[started] {
                    BusySection(bottle: started, task: task)
                }
                if let error { Text(error).foregroundStyle(.red).font(.callout) }
            }
            .formStyle(.grouped)
            .disabled(started != nil && library.isBusy(started!))
            HStack {
                if library.runtimes.isEmpty {
                    Text("설치된 Wine 런타임이 없습니다").font(.caption).foregroundStyle(.orange)
                    Button("처음 설정…") { library.sheet = .firstRun }.controlSize(.small)
                }
                Spacer()
                Button(started == nil ? "취소" : "닫기") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(started.map { library.isBusy($0) } ?? false)
                if started == nil || library.busy[started!]?.failure != nil {
                    Button("만들기", action: create).keyboardShortcut(.defaultAction)
                        .disabled(name.isEmpty || library.runtimes.isEmpty)
                }
            }
            .padding(20)
        }
        .frame(width: 540)
        .onChange(of: locale) { _, value in japaneseFonts = value == "ja_JP.UTF-8" }
        .onChange(of: runtime) { _, value in
            let flavor = library.runtimeFlavor(value)
            if !renderer.isSupported(by: flavor ?? .staging) || flavor?.hasD3DMetal == true {
                renderer = Renderer.preferred(for: flavor ?? .staging)
            }
        }
    }

    private func create() {
        error = nil
        let bottle = name.trimmingCharacters(in: .whitespaces)
        if let started { library.dismissTask(started) }
        do {
            try library.createBottle(name: bottle, runtime: runtime, locale: locale, renderer: renderer, japaneseFonts: japaneseFonts) { ok in
                if ok {
                    onCreated(bottle)
                    dismiss()
                }
            }
            started = bottle
        } catch {
            self.error = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }
}

struct AddGameSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let onAdded: (GameProfile) -> Void

    @State private var exe: URL?
    @State private var title = ""
    @State private var bottle = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("게임 추가").font(.title3.bold()).padding([.top, .horizontal], 20)
            Form {
                LabeledContent("실행 파일") {
                    HStack {
                        Text(exe?.path ?? "고르지 않음").lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(exe == nil ? .secondary : .primary)
                        Button("고르기…", action: choose)
                    }
                }
                TextField("제목", text: $title, prompt: Text("비워 두면 id"))
                Picker("보틀", selection: $bottle) {
                    ForEach(library.bottles, id: \.name) { Text("\($0.name) (\($0.renderer.rawValue))").tag($0.name) }
                }
                if let error { Text(error).foregroundStyle(.red).font(.callout) }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("추가", action: add).keyboardShortcut(.defaultAction).disabled(exe == nil || bottle.isEmpty)
            }
            .padding(20)
        }
        .frame(width: 520)
        .onAppear {
            bottle = library.bottles.first?.name ?? ""
            if let pending = library.pendingExe {
                library.pendingExe = nil
                use(pending)
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "exe") ?? .item]
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.paths.gamesDir
        panel.message = "게임 실행 파일(.exe)을 고르세요"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        use(url)
    }

    private func use(_ url: URL) {
        exe = url
        if title.isEmpty {
            // Unity·Unreal 등은 exe 이름이 곧 게임 이름인 경우가 많다
            let name = url.deletingPathExtension().lastPathComponent
            title = name.lowercased() == "game" ? url.deletingLastPathComponent().lastPathComponent : name
        }
    }

    private func add() {
        guard let exe else { return }
        do {
            let game = try library.addGame(exe: exe, title: title, bottle: bottle)
            onAdded(game)
            dismiss()
        } catch {
            self.error = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }
}
