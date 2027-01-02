import SwiftUI
import TequilaKit

// MARK: - 준비 창

struct RecipeSheetView: View {
    let sheet: RecipeSheet

    var body: some View {
        switch sheet {
        case .prepare(let request): PrepareSheet(request: request)
        case .installClient(let client): InstallClientSheet(client: client)
        }
    }
}

/// 빠진 것이 있거나 DXVK 버전이 확인한 것과 다를 때 켜기 전에 물음
private struct PrepareSheet: View {
    @Environment(Library.self) private var library
    let request: PrepareRequest

    private var bottle: String { request.game.bottle }
    /// 이 창에서 시작한 작업
    private var task: BusyTask? { library.preparing == request.game.id ? library.busy[bottle] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(request.game.displayTitle).font(.title3.bold())
            if let dxvk = request.check.differentDXVK, request.check.missing.isEmpty {
                Text(L("확인한 버전은 DXVK \(dxvk.verified), 지금은 \(dxvk.current)입니다."))
            } else {
                Text(L("이 게임을 켜려면 다음이 필요합니다."))
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(request.check.missing) { Text("• \($0.summary)") }
                }
            }
            if !request.impact.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(request.impact, id: \.self) { Text($0) }
                }
                .font(.callout).foregroundStyle(.secondary)
            }
            if let task { TaskProgressView(task: task) }
            buttons
        }
        .fixedSize(horizontal: false, vertical: true) // 긴 글이 잘리지 않게
        .padding(20)
        .frame(width: 440)
        .interactiveDismissDisabled(task.map { !$0.finished } ?? false)
    }

    @ViewBuilder private var buttons: some View {
        HStack {
            if library.isBusy(bottle), task == nil {
                Text(L("이 보틀에서 다른 작업을 하고 있습니다")).font(.caption).foregroundStyle(.orange)
            }
            Spacer()
            if let task, !task.finished {
                EmptyView()
            } else if request.check.missing.isEmpty, request.check.differentDXVK != nil {
                Button(L("취소"), role: .cancel) { library.postpone(request) }
                    .keyboardShortcut(.cancelAction)
                Button(playsNext ? L("이대로 켜기") : L("이대로 쓰기")) { library.acceptDXVK(request) }
                Button(task == nil ? L("바꾸기") : L("다시 시도")) { library.prepare(request) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(library.isBusy(bottle))
            } else {
                Button(L("나중에"), role: .cancel) { library.postpone(request) }
                    .keyboardShortcut(.cancelAction)
                Button(task == nil ? L("준비하기") : L("다시 시도")) { library.prepare(request) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(library.isBusy(bottle))
            }
        }
    }

    private var playsNext: Bool {
        if case .play = request.next { return true }
        return false
    }
}

/// 진행 중이거나 실패한 작업 (창 안에)
private struct TaskProgressView: View {
    let task: BusyTask

    var body: some View {
        if let failure = task.failure {
            Label(failure, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let fraction = task.fraction {
                    ProgressView(value: min(max(fraction, 0), 1))
                } else {
                    ProgressView().progressViewStyle(.linear)
                }
                Text(task.lines.last ?? task.title).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}

// MARK: - 클라이언트 설치 창

private struct InstallClientSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let client: ClientApp
    @State private var downloads: [ClientInstaller.Download] = []
    @State private var bottleExists = false

    private var bottle: String { client.setup?.bottle ?? client.id }
    private var task: BusyTask? { library.busy[bottle] }
    private var running: Bool { task.map { !$0.finished } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("\(client.name) 설치")).font(.title3.bold())
            if let question = library.fileQuestion {
                Text(L("확인한 설치 파일과 다릅니다. \(client.name)가 새 버전을 냈을 수 있습니다."))
                Text(question.text).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                HStack {
                    Spacer()
                    Button(L("그만두기"), role: .cancel) { library.answerFileQuestion(false) }
                        .keyboardShortcut(.cancelAction)
                    Button(L("계속")) { library.answerFileQuestion(true) }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("받을 것")).font(.headline)
                    ForEach(downloads, id: \.name) { Text("• \($0.summary)") }
                }
                Text(bottleExists ? L("이미 있는 \"\(bottle)\" 보틀에 설치합니다. 그 보틀에서 켜져 있는 프로그램은 끕니다.")
                     : L("\"\(bottle)\" 보틀을 새로 만듭니다. Steam과는 따로 돕니다."))
                Text(L("설치 창이 뜨면 직접 누르세요. 로그인은 설치가 끝나면 \(client.name) 창에서 합니다."))
                    .font(.callout).foregroundStyle(.secondary)
                if let task { TaskProgressView(task: task) }
                HStack {
                    Spacer()
                    Button(running ? L("숨기기") : L("취소"), role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .help(running ? L("설치는 계속됩니다") : "")
                    if !running {
                        Button(task?.failure == nil ? L("설치") : L("다시 시도")) { library.install(client) }
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true) // 긴 글이 잘리지 않게
        .padding(20)
        .frame(width: 460)
        .interactiveDismissDisabled(library.fileQuestion != nil)
        .onAppear(perform: refresh)
        .onChange(of: running) { refresh() }
    }

    private func refresh() {
        guard !running else { return }
        downloads = library.clientInstaller(client)?.downloads() ?? []
        bottleExists = library.bottle(bottle) != nil
    }
}

// MARK: - 알림

/// 바탕화면 오른쪽 아래에 쌓이는 알림
struct DesktopNotices: View {
    @Environment(Library.self) private var library
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            ForEach(library.notices) { notice in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(notice.title).font(.system(size: 13, weight: .semibold))
                        Text(notice.text).font(.system(size: 12)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let game = notice.prepare {
                            Button(L("준비하기")) { library.dismissNotice(notice.id); library.askToPrepare(game) }
                                .controlSize(.small)
                                .padding(.top, 4)
                        }
                        if let link = notice.link {
                            Button(L("받기")) { library.dismissNotice(notice.id); openURL(link) }
                                .controlSize(.small)
                                .padding(.top, 4)
                        }
                    }
                    Spacer(minLength: 0)
                    Button { library.dismissNotice(notice.id) } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help(L("닫기"))
                }
                .padding(12)
                .frame(width: 320)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.12)) }
                .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(12)
        .animation(.easeOut(duration: 0.2), value: library.notices.map(\.id))
    }
}

// MARK: - 상세 화면

/// 게임 상세 화면의 레시피 칸. 레시피가 없는 게임에는 보이지 않음
struct RecipeSection: View {
    @Environment(Library.self) private var library
    let game: GameProfile

    var body: some View {
        if let entry = library.recipeState.games[game.id] {
            Section {
                Toggle(L("확인된 설정 쓰기"), isOn: Binding(get: { entry.enabled }, set: { library.setRecipe(game.id, enabled: $0) }))
                if let recipe = library.recipe(entry.recipe) {
                    details(recipe)
                    if entry.enabled { readiness }
                } else {
                    Text(L("이 게임의 레시피를 찾을 수 없습니다 (\(entry.recipe)). 앱을 업데이트하거나 레시피를 끄세요")).foregroundStyle(.orange)
                }
            } header: {
                Text(L("레시피"))
            } footer: {
                Text(L("앱에 들어 있는, 실제로 켜 본 설정입니다. 끄면 값과 준비 확인을 쓰지 않습니다. 켜는 방법은 그대로입니다."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else if let id = library.recipeOffers[game.id], let recipe = library.recipe(id) {
            Section(L("레시피")) {
                HStack {
                    Text(L("이 게임에는 확인된 설정이 있습니다. 직접 넣은 값 중 다른 것은 그대로 두고 먼저 씁니다."))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L("레시피 사용")) { library.setRecipe(game.id, enabled: true) }
                }
                details(recipe)
            }
        }
    }

    @ViewBuilder private func details(_ recipe: Recipe) -> some View {
        LabeledContent(L("확인한 기기")) {
            VStack(alignment: .trailing, spacing: 2) {
                ForEach(recipe.verified, id: \.self) { v in
                    Text("\(v.chip) · macOS \(v.macOS) · \(v.date)").help(v.note ?? "")
                }
                if !recipe.isVerified(chip: MacInfo.chip, macOSMajor: MacInfo.macOSMajor) {
                    Text(L("이 기기에서는 아직 확인하지 않았습니다")).foregroundStyle(.orange)
                }
            }
        }
        if !recipe.notices.isEmpty {
            LabeledContent(L("알아 둘 것")) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(recipe.notices, id: \.text) { Text($0.text) }
                }
            }
        }
    }

    @ViewBuilder private var readiness: some View {
        if let check = (try? RecipeNeeds(paths: library.paths).check(game))?.check {
            if let minimum = check.unsupportedMacOS {
                Text(L("이 레시피에는 macOS \(minimum) 이상이 필요합니다")).foregroundStyle(.orange)
            } else if !check.missing.isEmpty {
                HStack {
                    Text(L("빠진 것: \(check.missing.map(\.title).joined(separator: ", "))")).foregroundStyle(.orange)
                    Spacer()
                    Button(L("준비하기…")) { library.askToPrepare(game.id) }.disabled(library.isBusy(game.bottle))
                }
            }
            if let different = verifiedDXVK {
                HStack {
                    Text(L("확인한 버전은 DXVK \(different.verified), 지금은 \(different.current)입니다")).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("바꾸기…")) { library.askToSwitchDXVK(game.id) }.disabled(library.isBusy(game.bottle))
                }
            }
            ForEach(check.remarks, id: \.self) { Text($0).font(.callout).foregroundStyle(.secondary) }
        }
    }

    /// "이대로 켜기"를 고른 뒤에도 여기서는 바꿀 수 있음
    private var verifiedDXVK: RecipeCheck.DifferentDXVK? {
        guard let entry = library.recipeState.games[game.id], let recipe = library.recipe(entry.recipe), let bottle = library.bottle(game.bottle) else { return nil }
        return RecipeNeeds(paths: library.paths).check(recipe, bottle: bottle, accepted: nil).differentDXVK
    }
}
