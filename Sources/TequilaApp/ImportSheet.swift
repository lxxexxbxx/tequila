import AppKit
import SwiftUI
import TequilaKit

extension Library {
    /// 윈도우 전송 폴더(manifest.json이 있는 폴더)인지
    static func isTransferPackage(_ url: URL) -> Bool {
        FileOps.isDirectory(url) && FileOps.exists(url.appendingPathComponent(TransferManifest.fileName))
    }

    func importPreview(package: URL, bottle: String) async -> Result<ImportPreview, Error> {
        let paths = paths, runner = runner
        return await Task.detached {
            Result { try WindowsImporter(paths: paths, runner: runner).preview(package: package, bottle: bottle) }
        }.value
    }

    /// `tequila import`. choices: 실행 파일 후보가 여럿인 게임 이름 → 고른 상대 경로 (빈 문자열이면 등록하지 않음)
    func runImport(package: URL, bottle: String, update: Bool, choices: [String: String]) {
        let paths = paths, runner = runner, home = home
        runBottleTask(bottle, title: L("윈도우에서 가져오기"), keepOnSuccess: true) { r in
            let options = WindowsImporter.Options(bottle: bottle, replaceOlder: update) { game, candidates in
                guard let chosen = choices[game.name] else { return candidates.first }
                return candidates.first { $0.relativePath == chosen }
            }
            let report = try WindowsImporter(paths: paths, runner: runner).run(package: package, options: options) { r.log("• \($0)") }
            for game in report.games {
                var parts: [String] = []
                if game.copiedFiles > 0 { parts.append(L("게임 파일 \(game.copiedFiles)개 복사")) }
                if game.saveFiles > 0 { parts.append(L("세이브 파일 \(game.saveFiles)개")) }
                if game.gameSaveFiles > 0 { parts.append(L("게임 폴더 안 세이브 \(game.gameSaveFiles)개")) }
                if game.replacedFiles > 0 { parts.append(L("\(game.replacedFiles)개 새것으로 교체")) }
                if game.skippedFiles > 0 { parts.append(L("이미 있어 건너뜀 \(game.skippedFiles)개")) }
                if !game.registryKeys.isEmpty { parts.append(L("레지스트리 키 \(game.registryKeys.count)개")) }
                if !game.registrySkipped.isEmpty { parts.append(L("이미 있는 레지스트리 키 \(game.registrySkipped.count)개 건너뜀")) }
                r.log("\(game.title) → \(HomePath.abbreviate(game.gameDir.path, home: home))\(parts.isEmpty ? "" : ": " + parts.joined(separator: ", "))")
                if let id = game.gameID {
                    r.log("  \(game.alreadyRegistered ? L("이미 등록됨") : L("등록함")): \(id)\(game.launcher == .nwjs ? L(" (맥용 NW.js로 실행)") : "")")
                }
                for w in game.warnings { r.log(L("  주의: \(w)")) }
            }
            if report.extraSaveFiles > 0 { r.log(L("추가 세이브 파일 \(report.extraSaveFiles)개")) }
        }
    }
}

/// 윈도우에서 tequila-export.ps1로 만든 전송 폴더를 들임
struct ImportSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var package: URL?
    @State private var bottle = ""
    @State private var update = false
    @State private var preview: ImportPreview?
    @State private var loading = false
    @State private var error: String?
    /// 게임 이름 → 고른 실행 파일 (빈 문자열: 등록하지 않음)
    @State private var choices: [String: String] = [:]
    @State private var started = false

    var body: some View {
        let task = started ? library.busy[bottle] : nil
        VStack(alignment: .leading, spacing: 0) {
            Text(L("윈도우에서 가져오기")).font(.title3.bold()).padding([.top, .horizontal], 20)
            Form {
                if let task {
                    resultSection(task)
                } else {
                    setupSection
                    if let preview { previewSections(preview) }
                }
                if let error { Text(error).foregroundStyle(.red).font(.callout).textSelection(.enabled) }
            }
            .formStyle(.grouped)
            .frame(minHeight: 240, idealHeight: 420, maxHeight: 520)
            HStack {
                if task?.finished == true {
                    Button(L("세이브 폴더 열기")) { library.open(library.savesDir(bottle)) }
                }
                Spacer()
                Button(started ? L("닫기") : L("취소")) {
                    if task?.finished == true { library.dismissTask(bottle) }
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .disabled(task.map { !$0.finished } ?? false)
                if !started {
                    Button(L("가져오기"), action: start)
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .disabled(preview == nil || bottle.isEmpty || loading || blocked != nil)
                }
            }
            .padding(20)
        }
        .frame(width: 620)
        .onAppear {
            let names = library.bottles.map(\.name)
            bottle = names.count == 1 ? names[0] : (names.contains("jp") ? "jp" : names.first ?? "")
            if let pending = library.pendingImport {
                library.pendingImport = nil
                use(pending)
            }
        }
        .onChange(of: bottle) { load() }
    }

    /// 가져오기를 막는 이유
    private var blocked: String? {
        if library.isBusy(bottle) { return L("이 보틀에서 다른 작업이 진행 중입니다") }
        if library.hasRunningGames(bottle) { return L("이 보틀에서 게임이 실행 중입니다. 끈 뒤에 가져오세요") }
        return nil
    }

    private var setupSection: some View {
        Section {
            LabeledContent(L("전송 폴더")) {
                HStack {
                    Text(package.map { HomePath.abbreviate($0.path, home: library.home) } ?? L("고르지 않음"))
                        .lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(package == nil ? .secondary : .primary)
                    Button(L("고르기…"), action: choose)
                }
            }
            Picker(L("보틀"), selection: $bottle) {
                ForEach(library.bottles, id: \.name) { Text("\($0.name) (\($0.renderer.rawValue))").tag($0.name) }
            }
            Toggle(isOn: $update) {
                Text(L("윈도우 쪽이 더 새로운 파일·레지스트리는 바꾸기"))
                Text(L("바뀌는 기존 파일은 휴지통으로 보냅니다. 끄면 이미 있는 것은 건너뜁니다")).font(.caption)
            }
            if let blocked { Text(blocked).font(.caption).foregroundStyle(.orange) }
        } footer: {
            Text(L("윈도우에서 tequila-export.ps1로 만든 폴더(manifest.json이 있는 폴더)를 고르세요. 게임은 ~/games로, 세이브는 ~/games/saves/<보틀>로 복사합니다. 여러 번 해도 안전합니다."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func previewSections(_ preview: ImportPreview) -> some View {
        if loading {
            HStack { ProgressView().controlSize(.small); Text(L("전송 폴더를 살펴보는 중…")).foregroundStyle(.secondary) }
        }
        ForEach(preview.games) { game in
            Section {
                LabeledContent(L("게임 폴더")) {
                    Text(folderText(game)).lineLimit(2).truncationMode(.middle)
                        .foregroundStyle(!game.hasSource && !game.destinationExists ? .orange : .primary)
                }
                if let id = game.registeredID {
                    LabeledContent(L("등록"), value: L("이미 등록됨 (\(id))"))
                } else if game.candidates.isEmpty {
                    LabeledContent(L("실행 파일"), value: game.hasSource || game.destinationExists ? L("찾지 못함, 나중에 게임 추가로") : "-")
                } else if game.ambiguous {
                    Picker(L("실행 파일"), selection: Binding(
                        get: { choices[game.name] ?? game.candidates[0].relativePath },
                        set: { choices[game.name] = $0 }
                    )) {
                        ForEach(game.candidates.prefix(9), id: \.relativePath) { Text($0.relativePath).tag($0.relativePath) }
                        Text(L("등록하지 않음")).tag("")
                    }
                } else {
                    LabeledContent(L("실행 파일"), value: game.candidates[0].relativePath)
                }
                let items = [
                    game.saves > 0 ? L("세이브 \(game.saves)곳") : nil,
                    game.gameSaves > 0 ? L("게임 폴더 안 세이브 \(game.gameSaves)곳") : nil,
                    game.registry > 0 ? L("레지스트리 키 \(game.registry)개") + (game.existingRegistry > 0 ? L(" (\(game.existingRegistry)개는 보틀에 이미 있음\(update ? L(": 덮어씀") : L(": 건너뜀")))") : "") : nil,
                ].compactMap { $0 }
                if !items.isEmpty { LabeledContent(L("세이브"), value: items.joined(separator: ", ")) }
                if game.missing > 0 {
                    Text(L("전송 폴더에서 \(game.missing)개 항목을 찾지 못했습니다")).font(.caption).foregroundStyle(.orange)
                }
                if game.registeredID == nil, game.engine == "unity" || game.engine == "unreal",
                   library.bottle(bottle)?.renderer == .wined3d {
                    Text(L("\(game.engine!) 게임은 대개 DXVK 보틀이 필요합니다")).font(.caption).foregroundStyle(.orange)
                }
            } header: {
                Text("\(game.title)\(game.engine.map { " · \($0)" } ?? "")")
            }
        }
        if preview.extraSaves > 0 {
            Section { Text(L("게임에 묶이지 않은 세이브 \(preview.extraSaves)곳도 세이브 폴더로 복사합니다")).font(.callout) }
        }
        if preview.games.isEmpty, preview.extraSaves == 0 {
            Text(L("전송 폴더에 가져올 것이 없습니다")).foregroundStyle(.secondary)
        }
    }

    private func resultSection(_ task: BusyTask) -> some View {
        Section {
            HStack {
                if task.failure != nil {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                } else if task.finished {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(task.failure != nil ? L("가져오기 실패") : (task.finished ? L("가져오기 완료") : L("가져오는 중…"))).bold()
            }
            if let failure = task.failure { Text(failure).foregroundStyle(.orange).textSelection(.enabled) }
            ScrollView {
                Text(task.lines.joined(separator: "\n"))
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 200)
        }
    }

    private func folderText(_ game: ImportPreview.Game) -> String {
        let path = HomePath.abbreviate(game.destination.path, home: library.home)
        if game.hasSource { return game.destinationExists ? L("\(path) (이미 있음: 없는 파일만 복사)") : L("\(path) (새로 복사)") }
        if game.destinationExists { return L("\(path) (이 맥에 있음)") }
        return L("전송 폴더에 없음, \(path)에 두면 등록됩니다")
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = L("윈도우에서 만든 전송 폴더(manifest.json이 있는 폴더)를 고르세요")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        use(url)
    }

    private func use(_ url: URL) {
        package = url
        choices = [:]
        load()
    }

    private func load() {
        guard let package, !bottle.isEmpty, !started else { return }
        loading = true
        error = nil
        let bottle = bottle
        Task {
            let result = await library.importPreview(package: package, bottle: bottle)
            loading = false
            switch result {
            case .success(let p): preview = p
            case .failure(let e):
                preview = nil
                error = (e as? TequilaError)?.message ?? e.localizedDescription
            }
        }
    }

    private func start() {
        guard let package, let preview else { return }
        var picked: [String: String] = [:]
        for game in preview.games where game.ambiguous && game.registeredID == nil {
            picked[game.name] = choices[game.name] ?? game.candidates[0].relativePath
        }
        library.dismissTask(bottle)
        library.runImport(package: package, bottle: bottle, update: update, choices: picked)
        started = true
    }
}
