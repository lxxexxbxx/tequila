import SwiftUI
import TequilaKit

/// appid 또는 상점 주소(store.steampowered.com/app/<appid>/...)에서 appid를 꺼냄
func parseSteamAppID(_ text: String) -> Int? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let n = Int(trimmed), n > 0 { return n }
    guard let range = trimmed.range(of: "/app/") else { return nil }
    let digits = trimmed[range.upperBound...].prefix { $0.isNumber }
    return Int(digits).flatMap { $0 > 0 ? $0 : nil }
}

struct SteamGetSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let onStart: (Int) -> Void

    @State private var input = ""
    @State private var account = ""
    @State private var bottle = ""
    @State private var register = true
    @State private var validate = false
    @State private var plan: SteamDownloadPlan?
    @State private var lookupError: String?
    @State private var looking = false
    @State private var startError: String?

    private var appid: Int? { parseSteamAppID(input) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    HStack {
                        TextField(L("appid 또는 상점 주소"), text: $input, prompt: Text(L("1234560 또는 store.steampowered.com/app/…")))
                            .onSubmit(lookup)
                        Button(L("확인", en: "Look Up"), action: lookup).disabled(appid == nil || looking)
                    }
                    if looking {
                        HStack { ProgressView().controlSize(.small); Text(L("상점 정보 확인 중…")).foregroundStyle(.secondary) }
                    } else if let plan, plan.appid == appid {
                        LabeledContent(L("게임"), value: plan.displayName)
                        if plan.info?.windows == false {
                            Text(L("상점 정보에 윈도우 버전이 없습니다")).font(.caption).foregroundStyle(.orange)
                        }
                        LabeledContent(plan.isUpdate ? L("업데이트할 폴더") : L("받을 폴더")) {
                            Text(HomePath.abbreviate(plan.target.path, home: library.home))
                                .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                        }
                    } else if let lookupError {
                        Text(lookupError).font(.caption).foregroundStyle(.red)
                    }
                } header: {
                    Text(L("Steam 게임 받기"))
                } footer: {
                    Text(L("Steam 맥용 steamcmd로 윈도우 빌드만 받습니다. 게임 안에서 Steam 연결(업적·클라우드)은 되지 않고, Steam 클라이언트가 꼭 있어야 하는 게임은 실행되지 않습니다."))
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section {
                    TextField(L("Steam 계정"), text: $account, prompt: Text(L("계정 이름 (영문, 숫자, _)")))
                    Toggle(L("받은 뒤 게임으로 등록"), isOn: $register).disabled(library.bottles.isEmpty)
                    if register, !library.bottles.isEmpty {
                        Picker(L("보틀"), selection: $bottle) {
                            ForEach(library.bottles, id: \.name) { b in
                                Text("\(b.name) (\(b.renderer.rawValue))").tag(b.name)
                            }
                        }
                    }
                    if library.bottles.isEmpty {
                        Text(L("보틀이 없어 받기만 합니다. 보틀을 만든 뒤 게임 추가로 등록하세요")).font(.caption).foregroundStyle(.secondary)
                    }
                    Toggle(L("받은 파일 전체 검사 (깨진 파일 복구)"), isOn: $validate)
                } footer: {
                    Text(L("저장된 로그인 정보로 받습니다. 처음이거나 만료됐으면 터미널을 열어 직접 로그인하게 안내합니다. 비밀번호는 앱이 받지 않습니다."))
                        .font(.caption).foregroundStyle(.secondary)
                }

                if library.isDownloading {
                    Text(L("다른 게임을 받는 중입니다. 끝난 뒤에 받을 수 있습니다")).foregroundStyle(.orange)
                }
                if let startError {
                    Text(startError).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button(L("취소")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("받기"), action: start)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(appid == nil || account.isEmpty || library.isDownloading)
            }
            .padding(12)
        }
        .frame(width: 520)
        .onAppear {
            account = library.savedSteamAccount() ?? ""
            bottle = library.bottle("steam") != nil ? "steam" : (library.bottles.first?.name ?? "")
            register = !library.bottles.isEmpty
        }
    }

    private func lookup() {
        guard let appid else { return }
        looking = true
        lookupError = nil
        Task {
            let result = await library.steamPlan(appid: appid)
            looking = false
            switch result {
            case .success(let p): plan = p
            case .failure(let error):
                plan = nil
                lookupError = (error as? TequilaError)?.message ?? error.localizedDescription
            }
        }
    }

    private func start() {
        guard let appid else { return }
        do {
            let name = plan?.appid == appid ? plan?.displayName : nil
            try library.startSteamDownload(
                appid: appid, account: account.trimmingCharacters(in: .whitespaces),
                bottle: register && !bottle.isEmpty ? bottle : nil, validate: validate, name: name
            )
            dismiss()
            onStart(appid)
        } catch {
            startError = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }
}

struct SteamDownloadView: View {
    @Environment(Library.self) private var library
    let download: SteamDownload
    let openGame: (String) -> Void

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: icon)
                        .font(.system(size: 32))
                        .foregroundStyle(color)
                        .frame(width: 56, height: 56)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(download.name).font(.title2.bold())
                        Text("appid \(download.appid) · \(download.isUpdate ? L("업데이트") : L("새로 받기")) · \(download.statusText)")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if download.running {
                        Button(L("취소"), role: .destructive) { library.cancelSteamDownload(download.appid) }
                    }
                }
                if download.running {
                    if let p = download.progress {
                        ProgressView(value: p.fraction) {
                            Text(p.stateText)
                        } currentValueLabel: {
                            Text(p.total > 0 ? "\(FileOps.formatBytes(p.received)) / \(FileOps.formatBytes(p.total))" : "")
                        }
                    } else {
                        HStack { ProgressView().controlSize(.small); Text(L("steamcmd 준비·로그인 중…")).foregroundStyle(.secondary) }
                    }
                }
                if let target = download.target {
                    LabeledContent(L("폴더")) {
                        Text(HomePath.abbreviate(target.path, home: library.home))
                            .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                    }
                }
                LabeledContent(L("등록할 보틀"), value: download.bottle ?? L("등록하지 않음"))
            }

            if let problem = download.loginNeeded {
                Section(L("로그인 필요")) {
                    Text(L("\(problem). 터미널에서 직접 로그인한 뒤 다시 받으세요."))
                    Text(L("비밀번호 입력은 화면에 보이지 않습니다. 입력 소스를 영문(ABC)으로 두고 입력하세요. Steam Guard 코드를 묻거나 휴대폰 Steam 앱에 승인 요청이 오면 처리하세요."))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button(L("터미널에서 로그인")) { library.openSteamLogin(account: download.account) }
                            .buttonStyle(.borderedProminent)
                        Button(L("다시 받기")) { library.retrySteamDownload(download.appid) }
                        Spacer()
                        Button(L("닫기")) { library.dismissDownload(download.appid) }
                    }
                }
            } else if let failure = download.failure {
                Section(L("실패")) {
                    Text(failure).textSelection(.enabled)
                    HStack {
                        Button(L("다시 받기")) { library.retrySteamDownload(download.appid) }
                        Spacer()
                        Button(L("닫기")) { library.dismissDownload(download.appid) }
                    }
                }
            } else if download.cancelled {
                Section {
                    Text(L("취소했습니다. 다시 받으면 받은 부분부터 이어 받습니다."))
                    HStack {
                        Button(L("다시 받기")) { library.retrySteamDownload(download.appid) }
                        Spacer()
                        Button(L("닫기")) { library.dismissDownload(download.appid) }
                    }
                }
            } else if let result = download.result {
                Section(L("완료")) {
                    Text(result).textSelection(.enabled)
                    HStack {
                        if let id = download.gameID, library.game(id) != nil {
                            Button(L("게임으로 가기")) { openGame(id) }.buttonStyle(.borderedProminent)
                        }
                        if let target = download.target {
                            Button(L("폴더 열기")) { library.open(target) }
                        }
                        Spacer()
                        Button(L("닫기")) { library.dismissDownload(download.appid) }
                    }
                }
            }

            Section(L("steamcmd 출력")) {
                if download.lines.isEmpty {
                    Text(L("아직 없습니다")).foregroundStyle(.secondary)
                } else {
                    Text(download.lines.suffix(12).joined(separator: "\n"))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let log = download.log {
                    HStack {
                        Spacer()
                        Button(L("전체 로그")) { library.open(log) }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var icon: String {
        if download.running { return "arrow.down.circle" }
        if download.loginNeeded != nil { return "person.crop.circle.badge.exclamationmark" }
        if download.failure != nil { return "exclamationmark.triangle" }
        if download.cancelled { return "xmark.circle" }
        return "checkmark.circle"
    }

    private var color: Color {
        if download.running { return .accentColor }
        if download.failure != nil || download.loginNeeded != nil { return .orange }
        if download.cancelled { return .secondary }
        return .green
    }
}
