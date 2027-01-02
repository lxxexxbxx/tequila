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
    // 영어로 쓰는 사람에게 일본어 게임이 기본은 아님
    @State private var japanese = Language.current == .korean
    @State private var bottleStarted: String?
    @State private var bottleError: String?
    @State private var cliMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Tequila 처음 설정")).font(.title2.bold())
                Text(L("윈도우 게임을 돌릴 준비를 합니다. 순서대로 진행하세요. 인터넷 연결이 필요합니다."))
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
                Button(L("진단 다시 하기")) { refresh() }
                Spacer()
                if state?.isComplete == true {
                    Button(L("게임 추가…")) { library.sheet = .addGame }
                    Button(L("완료")) { dismiss() }.keyboardShortcut(.defaultAction)
                } else {
                    Button(L("나중에")) { dismiss() }.keyboardShortcut(.cancelAction)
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
                    detail: L("Wine은 인텔(x86_64) 프로그램이라 Apple Silicon 맥에서는 Rosetta 2가 있어야 합니다"))
            if state?.rosetta == false {
                HStack {
                    Button(rosettaInstalling ? L("설치하는 중…") : L("Rosetta 2 설치"), action: installRosetta)
                        .disabled(rosettaInstalling)
                    Text(L("관리자 암호 창이 뜹니다")).font(.caption).foregroundStyle(.secondary)
                }
                if let rosettaError { Text(rosettaError).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }
            }
        } header: { Text(L("1단계")) }
    }

    private func installRosetta() {
        rosettaInstalling = true
        rosettaError = nil
        Task.detached {
            var error: NSDictionary?
            let script = NSAppleScript(source: FirstRun.rosettaInstallScript)
            _ = script?.executeAndReturnError(&error)
            let message = error.map { L("설치하지 못했습니다: \($0[NSAppleScript.errorMessage] ?? $0). 터미널에서 직접 실행해도 됩니다: softwareupdate --install-rosetta --agree-to-license") }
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
            StepRow(done: state?.runtime, title: L("Wine 런타임"),
                    detail: library.runtimes.isEmpty
                        ? L("wine-staging \(Pinned.wineStaging)을 받습니다 (수백 MB, 이 tequila로 확인한 버전)")
                        : L("설치됨: \(library.runtimes.map(\.id).joined(separator: ", "))"))
            if let task = library.busy[Library.runtimeTask] {
                BusySection(bottle: Library.runtimeTask, task: task)
            }
            if state?.runtime == false && !library.isBusy(Library.runtimeTask) {
                Button(L("wine-staging \(Pinned.wineStaging) 설치")) {
                    library.dismissTask(Library.runtimeTask)
                    library.installRuntime(version: nil, flavor: .staging)
                }
                .disabled(state?.rosetta != true)
            }
        } header: { Text(L("2단계")) }
    }

    // MARK: 3. 보틀

    private var bottleSection: some View {
        Section {
            StepRow(done: state?.bottle, title: L("보틀"),
                    detail: library.bottles.isEmpty
                        ? L("게임을 넣을 윈도우 환경(C: 드라이브)입니다. 하나로 여러 게임을 돌릴 수 있습니다")
                        : L("있음: \(library.bottles.map(\.name).joined(separator: ", "))"))
            if state?.bottle == false {
                TextField(L("이름"), text: $bottleName).disabled(bottleStarted != nil)
                Toggle(L("일본어 게임용 (일본어 로캘·폰트)"), isOn: $japanese).disabled(bottleStarted != nil)
                Text(L("렌더러: \(FirstRun.suggestedRenderer() == .dxvk ? L("DXVK \(Pinned.dxvk) + KosmicKrisp (DirectX 9~11, Unity·Unreal 등)") : L("wined3d (macOS 26 미만이라 DXVK 3.2를 쓸 수 없음)"))"))
                    .font(.caption).foregroundStyle(.secondary)
                if let started = bottleStarted, let task = library.busy[started] {
                    BusySection(bottle: started, task: task)
                }
                if let bottleError { Text(bottleError).font(.caption).foregroundStyle(.orange) }
                if bottleStarted == nil || library.busy[bottleStarted!]?.failure != nil {
                    Button(L("보틀 만들기"), action: createBottle)
                        .disabled(state?.runtime != true || bottleName.isEmpty)
                }
            }
        } header: { Text(L("3단계")) }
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
                StepRow(done: status == .installed, title: L("명령줄 도구 tequila (선택)"),
                        detail: status == .installed ? L("터미널에서 tequila를 쓸 수 있습니다") : L("터미널에서도 쓰려면 ~/.local/bin에 연결하고 ~/.zprofile에 PATH를 넣습니다"))
                if status != .installed {
                    Button(L("명령줄 도구 설치")) {
                        do {
                            let added = try installer.install(embedded: embedded)
                            cliMessage = added ? L("설치했습니다. ~/.zprofile에 PATH를 넣었으니 새 터미널 창부터 쓸 수 있습니다") : L("설치했습니다")
                        } catch {
                            cliMessage = L("설치하지 못했습니다: \(error.localizedDescription)")
                        }
                    }
                }
                if let cliMessage { Text(cliMessage).font(.caption).foregroundStyle(.secondary) }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("명령줄 도구 tequila (선택)")).bold()
                    Text(L("이 앱에는 CLI가 들어 있지 않습니다 (swift build로 띄운 개발용 실행)")).font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: { Text(L("4단계 (선택)")) }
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
