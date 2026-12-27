import AppKit
import SwiftUI
import TequilaKit

/// 처음 실행 안내: Rosetta 2 → Wine 런타임 → 보틀 → (선택) 명령줄 도구.
/// 런타임이나 보틀이 없으면 창을 열 때 뜨고, 메뉴 "처음 설정…"으로 다시 열 수 있음
struct FirstRunSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let onBottleCreated: (String) -> Void

    @State private var state: FirstRun.State?
    @State private var rosettaInstalling = false
    @State private var rosettaError: String?
    @State private var bottleName = "games"
    @State private var japanese = true
    @State private var bottleStarted: String?
    @State private var bottleError: String?
    @State private var cliMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Tequila 처음 설정").font(.title2.bold())
                Text("윈도우 게임을 돌릴 준비를 합니다. 순서대로 진행하세요. 인터넷 연결이 필요합니다.")
                    .foregroundStyle(.secondary)
            }
            .padding([.top, .horizontal], 20)

            Form {
                rosettaSection
                runtimeSection
                bottleSection
                cliSection
            }
            .formStyle(.grouped)

            HStack {
                Button("진단 다시 하기") { refresh() }
                Spacer()
                if state?.isComplete == true {
                    Button("게임 추가…") { library.sheet = .addGame }
                    Button("완료") { dismiss() }.keyboardShortcut(.defaultAction)
                } else {
                    Button("나중에") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
            .padding(20)
        }
        .frame(width: 600, height: 520)
        .onAppear(perform: refresh)
        .onChange(of: library.runtimes.count) { _, _ in refresh() }
        .onChange(of: library.bottles.count) { _, _ in refresh() }
    }

    // MARK: 1. Rosetta

    private var rosettaSection: some View {
        Section {
            StepRow(done: state?.rosetta, title: "Rosetta 2",
                    detail: "Wine은 인텔(x86_64) 프로그램이라 Apple Silicon 맥에서는 Rosetta 2가 있어야 합니다")
            if state?.rosetta == false {
                HStack {
                    Button(rosettaInstalling ? "설치하는 중…" : "Rosetta 2 설치", action: installRosetta)
                        .disabled(rosettaInstalling)
                    Text("관리자 암호 창이 뜹니다").font(.caption).foregroundStyle(.secondary)
                }
                if let rosettaError { Text(rosettaError).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }
            }
        } header: { Text("1단계") }
    }

    private func installRosetta() {
        rosettaInstalling = true
        rosettaError = nil
        Task.detached {
            var error: NSDictionary?
            let script = NSAppleScript(source: FirstRun.rosettaInstallScript)
            _ = script?.executeAndReturnError(&error)
            let message = error.map { "설치하지 못했습니다: \($0[NSAppleScript.errorMessage] ?? $0). 터미널에서 직접 실행해도 됩니다: softwareupdate --install-rosetta --agree-to-license" }
            await MainActor.run {
                rosettaInstalling = false
                rosettaError = message
                refresh()
            }
        }
    }

    // MARK: 2. 런타임

    private var runtimeSection: some View {
        Section {
            StepRow(done: state?.runtime, title: "Wine 런타임",
                    detail: library.runtimes.isEmpty
                        ? "wine-staging \(Pinned.wineStaging)을 받습니다 (수백 MB, 이 tequila로 확인한 버전)"
                        : "설치됨: \(library.runtimes.map(\.id).joined(separator: ", "))")
            if let task = library.busy[Library.runtimeTask] {
                BusySection(bottle: Library.runtimeTask, task: task)
            }
            if state?.runtime == false && !library.isBusy(Library.runtimeTask) {
                Button("wine-staging \(Pinned.wineStaging) 설치") {
                    library.dismissTask(Library.runtimeTask)
                    library.installRuntime(version: nil, flavor: .staging)
                }
                .disabled(state?.rosetta != true)
            }
        } header: { Text("2단계") }
    }

    // MARK: 3. 보틀

    private var bottleSection: some View {
        Section {
            StepRow(done: state?.bottle, title: "보틀",
                    detail: library.bottles.isEmpty
                        ? "게임을 넣을 윈도우 환경(C: 드라이브)입니다. 하나로 여러 게임을 돌릴 수 있습니다"
                        : "있음: \(library.bottles.map(\.name).joined(separator: ", "))")
            if state?.bottle == false {
                TextField("이름", text: $bottleName).disabled(bottleStarted != nil)
                Toggle("일본어 게임용 (일본어 로캘·폰트)", isOn: $japanese).disabled(bottleStarted != nil)
                Text("렌더러: \(FirstRun.suggestedRenderer() == .dxvk ? "DXVK \(Pinned.dxvk) + KosmicKrisp (DirectX 9~11, Unity·Unreal 등)" : "wined3d (macOS 26 미만이라 DXVK 3.2를 쓸 수 없음)")")
                    .font(.caption).foregroundStyle(.secondary)
                if let started = bottleStarted, let task = library.busy[started] {
                    BusySection(bottle: started, task: task)
                }
                if let bottleError { Text(bottleError).font(.caption).foregroundStyle(.orange) }
                if bottleStarted == nil || library.busy[bottleStarted!]?.failure != nil {
                    Button("보틀 만들기", action: createBottle)
                        .disabled(state?.runtime != true || bottleName.isEmpty)
                }
            }
        } header: { Text("3단계") }
    }

    private func createBottle() {
        bottleError = nil
        let name = bottleName.trimmingCharacters(in: .whitespaces)
        if let bottleStarted { library.dismissTask(bottleStarted) }
        do {
            try library.createBottle(
                name: name, runtime: nil, locale: japanese ? "ja_JP.UTF-8" : nil,
                renderer: FirstRun.suggestedRenderer(), japaneseFonts: japanese
            ) { ok in
                if ok { onBottleCreated(name) }
                refresh()
            }
            bottleStarted = name
        } catch {
            bottleError = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }

    // MARK: 4. 명령줄 도구

    private var cliSection: some View {
        Section {
            if let embedded = CLIInstaller.embedded(in: Bundle.main.bundleURL) {
                let installer = CLIInstaller()
                let status = installer.status(embedded: embedded)
                StepRow(done: status == .installed, title: "명령줄 도구 tequila (선택)",
                        detail: status == .installed ? "터미널에서 tequila를 쓸 수 있습니다" : "터미널에서도 쓰려면 ~/.local/bin에 연결하고 ~/.zprofile에 PATH를 넣습니다")
                if status != .installed {
                    Button("명령줄 도구 설치") {
                        do {
                            let added = try installer.install(embedded: embedded)
                            cliMessage = added ? "설치했습니다. ~/.zprofile에 PATH를 넣었으니 새 터미널 창부터 쓸 수 있습니다" : "설치했습니다"
                        } catch {
                            cliMessage = "설치하지 못했습니다: \(error.localizedDescription)"
                        }
                    }
                }
                if let cliMessage { Text(cliMessage).font(.caption).foregroundStyle(.secondary) }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("명령줄 도구 tequila (선택)").bold()
                    Text("이 앱에는 CLI가 들어 있지 않습니다 (swift build로 띄운 개발용 실행)").font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: { Text("4단계 (선택)") }
    }

    private func refresh() {
        library.reload()
        let paths = library.paths, runner = library.runner
        Task.detached {
            let next = FirstRun.state(paths: paths, runner: runner)
            await MainActor.run { state = next }
        }
    }
}

/// 단계 한 줄: 완료(초록 체크)·해야 함(빈 원)·확인 중(돌아가는 표시)
private struct StepRow: View {
    let done: Bool?
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                switch done {
                case .some(true): Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .some(false): Image(systemName: "circle").foregroundStyle(.secondary)
                case .none: ProgressView().controlSize(.small)
                }
            }
            .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).bold()
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
