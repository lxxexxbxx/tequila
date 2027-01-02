import SwiftUI
import TequilaKit

/// 설정 창(⌘,): Wine 런타임, 맥용 NW.js, steamcmd
struct ComponentsView: View {
    var body: some View {
        TabView {
            RuntimeTab().tabItem { Label(L("Wine 런타임"), systemImage: "wineglass") }
            NWJSTab().tabItem { Label("NW.js", systemImage: "globe") }
            SteamTab().tabItem { Label("Steam", systemImage: "arrow.down.circle") }
            DoctorTab().tabItem { Label(L("진단"), systemImage: "stethoscope") }
        }
        .frame(width: 640, height: 500)
    }
}

private struct RuntimeTab: View {
    @Environment(Library.self) private var library
    @State private var flavor: WineFlavor = .staging
    @State private var releases: [AvailableRelease] = []
    @State private var loading = false
    @State private var loadError: String?
    @State private var removing: String?

    var body: some View {
        let usage = library.runtimeUsage()
        let busy = library.isBusy(Library.runtimeTask)
        Form {
            if let task = library.busy[Library.runtimeTask] {
                BusySection(bottle: Library.runtimeTask, task: task)
            }
            Section(L("설치된 런타임")) {
                if library.runtimes.isEmpty {
                    Text(L("설치된 런타임이 없습니다. 아래에서 설치하세요.")).foregroundStyle(.secondary)
                }
                ForEach(library.runtimes, id: \.id) { info in
                    let users = usage[info.id] ?? []
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(info.id).bold()
                                if info.id == library.defaultRuntimeID {
                                    Text(L("기본")).font(.caption).padding(.horizontal, 6).padding(.vertical, 1)
                                        .background(.tint.opacity(0.2), in: Capsule())
                                }
                            }
                            Text(L("\(info.wineVersionString) · 보틀 \(users.count)개\(users.isEmpty ? "" : " (\(users.joined(separator: ", ")))")"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if info.id != library.defaultRuntimeID {
                            Button(L("기본으로")) { library.setDefaultRuntime(info.id) }
                        }
                        Button(L("휴지통으로…")) { removing = info.id }
                            .disabled(!users.isEmpty)
                            .help(users.isEmpty ? L("런타임 폴더를 휴지통으로 옮깁니다") : L("이 런타임을 쓰는 보틀이 있어 지울 수 없습니다"))
                    }
                }
            }
            Section {
                HStack {
                    Picker(L("종류"), selection: $flavor) {
                        ForEach(library.visibleFlavors, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .frame(maxWidth: 220)
                    Spacer()
                    Button(flavor == .staging ? L("검증 버전 \(Pinned.wineStaging) 설치") : L("최신 설치")) { library.installRuntime(version: nil, flavor: flavor) }
                        .disabled(busy)
                        .help(flavor == .staging ? L("이 tequila로 확인한 버전입니다. 다른 버전은 목록 불러오기에서 고르세요") : L("GitHub의 최신 정식 릴리스"))
                    Button(L("목록 불러오기"), action: load).disabled(loading)
                }
                if loading {
                    HStack { ProgressView().controlSize(.small); Text(L("GitHub에서 불러오는 중…")).foregroundStyle(.secondary) }
                }
                if let loadError { Text(loadError).foregroundStyle(.red).font(.callout) }
                ForEach(releases, id: \.version) { item in
                    let id = RuntimeInfo.makeID(flavor: flavor, version: item.version)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.version).bold()
                            Text(([item.release.publishedDate] + (item.release.prerelease ? ["prerelease"] : [])
                                  + (item.needsSystemGStreamer ? [L("GStreamer 별도 필요")] : [])).joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if library.runtimes.contains(where: { $0.id == id }) {
                            Text(L("설치됨")).foregroundStyle(.secondary)
                        } else if item.match.asset == nil {
                            Text(L("파일 후보가 여럿, CLI에서 --asset")).font(.caption).foregroundStyle(.secondary)
                        } else {
                            Button(L("설치")) { library.installRuntime(version: item.version, flavor: flavor) }.disabled(busy)
                        }
                    }
                }
            } header: {
                Text(L("설치"))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("staging·devel·stable은 Gcenx/macOS_Wine_builds의 WineHQ 빌드, gptk는 Gcenx/game-porting-toolkit의 애플 Game Porting Toolkit(Wine 7.7 기반 + D3DMetal: DirectX 11/12 → Metal)입니다. 보틀마다 런타임을 고를 수 있고, 고르지 않은 보틀은 기본 런타임을 씁니다."))
                    if flavor == .gptk {
                        Text(RuntimeManager.gptkLicenseNotice).foregroundStyle(.orange)
                    }
                    Toggle(L("gptk(애플 Game Porting Toolkit, 개발·테스트용 라이선스) 보이기"), isOn: Binding(
                        get: { library.showGPTK },
                        set: { value in
                            library.showGPTK = value
                            if !value, flavor == .gptk { flavor = .staging }
                        }
                    ))
                    .toggleStyle(.checkbox)
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onChange(of: flavor) { releases = []; loadError = nil }
        .confirmationDialog(L("런타임 \(removing ?? "")을(를) 휴지통으로 옮길까요?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button(L("휴지통으로"), role: .destructive) {
                if let removing { library.removeRuntime(removing) }
            }
        }
    }

    private func load() {
        loading = true
        loadError = nil
        let flavor = flavor
        Task {
            switch await library.availableRuntimes(flavor: flavor) {
            case .success(let list): releases = list
            case .failure(let error): loadError = (error as? TequilaError)?.message ?? error.localizedDescription
            }
            loading = false
        }
    }
}

private struct NWJSTab: View {
    @Environment(Library.self) private var library

    var body: some View {
        let versions = library.nwjsVersions()
        Form {
            if let task = library.busy[Library.nwjsTask] {
                BusySection(bottle: Library.nwjsTask, task: task)
            }
            Section {
                if versions.isEmpty {
                    Text(L("설치된 NW.js가 없습니다")).foregroundStyle(.secondary)
                }
                ForEach(Array(versions.enumerated()), id: \.element) { i, v in
                    LabeledContent(v, value: i == 0 ? L("사용 중") : "")
                }
                HStack {
                    Spacer()
                    Button(versions.isEmpty ? L("최신 안정 버전 설치") : L("최신 안정 버전으로 업데이트")) { library.installNWJS() }
                        .disabled(library.isBusy(Library.nwjsTask))
                }
            } header: {
                Text(L("맥용 NW.js"))
            } footer: {
                Text(L("RPG Maker MV/MZ처럼 nw.dll·package.json이 있는 게임을 Wine 없이 실행할 때 씁니다. nwjs.io에서 받고 체크섬을 확인합니다."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct SteamTab: View {
    @Environment(Library.self) private var library
    @State private var account = ""

    var body: some View {
        Form {
            if let task = library.busy[Library.steamcmdTask] {
                BusySection(bottle: Library.steamcmdTask, task: task)
            }
            Section {
                LabeledContent("steamcmd", value: library.steamcmdInstalled ? L("설치됨") : L("없음"))
                HStack {
                    Spacer()
                    Button(library.steamcmdInstalled ? L("업데이트") : L("설치")) { library.updateSteamCMD() }
                        .disabled(library.isBusy(Library.steamcmdTask) || library.isDownloading)
                }
            } header: {
                Text("steamcmd")
            } footer: {
                Text(L("Steam 게임 받기(⌥⌘N)를 처음 쓸 때 자동으로 설치되므로 따로 설치하지 않아도 됩니다."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                TextField(L("Steam 계정"), text: $account, prompt: Text(L("계정 이름 (영문, 숫자, _)")))
                HStack {
                    Spacer()
                    Button(L("터미널에서 로그인")) { library.openSteamLogin(account: account.trimmingCharacters(in: .whitespaces)) }
                        .disabled(account.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text(L("로그인"))
            } footer: {
                Text(L("터미널이 열리면 비밀번호와 Steam Guard를 직접 입력하세요 (앱은 비밀번호를 받지 않습니다). 입력은 화면에 보이지 않으니 입력 소스를 영문(ABC)으로 두세요. 받기에 쓰는 계정은 받기 화면에서 정합니다."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { account = library.savedSteamAccount() ?? "" }
    }
}

/// `tequila doctor`: 실행 환경 점검
private struct DoctorTab: View {
    @Environment(Library.self) private var library
    @State private var checks: [DoctorCheck] = []
    @State private var running = false

    var body: some View {
        Form {
            Section {
                if running && checks.isEmpty {
                    HStack { ProgressView().controlSize(.small); Text(L("점검 중…")).foregroundStyle(.secondary) }
                }
                ForEach(Array(checks.enumerated()), id: \.offset) { _, check in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: icon(check.status)).foregroundStyle(color(check.status))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(check.title).bold()
                            Text(check.detail).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                            if let fix = check.fix {
                                Text("→ \(fix)").font(.callout).textSelection(.enabled)
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text(L("실행 환경 점검"))
                    Spacer()
                    Button(L("다시 점검"), action: run).disabled(running)
                }
            } footer: {
                Text(L("CLI의 tequila doctor와 같습니다. 런타임, Rosetta 2, 디스크 공간, 보틀 상태를 확인합니다."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { if checks.isEmpty { run() } }
    }

    private func run() {
        running = true
        Task {
            checks = await library.runDoctor()
            running = false
        }
    }

    private func icon(_ status: CheckStatus) -> String {
        switch status {
        case .ok: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.octagon.fill"
        }
    }

    private func color(_ status: CheckStatus) -> Color {
        switch status {
        case .ok: return .green
        case .warn: return .orange
        case .fail: return .red
        }
    }
}
