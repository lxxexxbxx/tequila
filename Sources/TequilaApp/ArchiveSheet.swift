import AppKit
import SwiftUI
import TequilaKit
import UniformTypeIdentifiers

/// 압축 파일을 게임 폴더(~/games)에 풀고 실행 파일을 골라 등록함
struct ArchiveSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let onAdded: (GameProfile) -> Void

    static let encodings: [(id: String, label: String)] = [
        ("cp932", L("일본어 (Shift-JIS): DLsite 등")),
        ("cp949", L("한국어 (CP949)")),
        ("utf-8", "UTF-8"),
    ]

    @State private var archive: URL?
    @State private var destination: URL?
    @State private var encoding = "cp932"
    @State private var extracting = false
    @State private var extracted: URL?
    @State private var topItems: [String] = []
    @State private var candidates: [ExeFinder.Candidate] = []
    @State private var exe = ""
    @State private var title = ""
    @State private var bottle = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("압축 파일로 게임 추가")).font(.title3.bold()).padding([.top, .horizontal], 20)
            Form {
                if extracted == nil { optionsSection } else { resultSection }
                if let error {
                    Text(error).foregroundStyle(.red).font(.callout).textSelection(.enabled)
                }
            }
            .formStyle(.grouped)
            HStack {
                if let extracted {
                    Button(L("폴더 열기")) { library.open(extracted) }
                    Button(L("다른 인코딩으로 다시 풀기"), action: retry)
                        .help(L("파일 이름이 깨져 보이면 방금 푼 폴더를 휴지통으로 보내고 다시 풉니다"))
                }
                Spacer()
                Button(extracted == nil ? L("취소") : L("닫기")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(extracting)
                if extracted == nil {
                    Button(L("풀기"), action: extract)
                        .keyboardShortcut(.defaultAction)
                        .disabled(archive == nil || destination == nil || extracting)
                } else {
                    Button(L("추가"), action: add)
                        .keyboardShortcut(.defaultAction)
                        .disabled(exe.isEmpty || bottle.isEmpty)
                }
            }
            .padding(20)
        }
        .frame(width: 560)
        .interactiveDismissDisabled(extracting)
        .onAppear {
            bottle = library.bottle("jp") != nil ? "jp" : (library.bottles.first?.name ?? "")
            if let pending = library.pendingArchive {
                library.pendingArchive = nil
                use(pending)
            }
        }
    }

    @ViewBuilder private var optionsSection: some View {
        Section {
            LabeledContent(L("압축 파일")) {
                HStack {
                    Text(archive?.lastPathComponent ?? L("고르지 않음")).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(archive == nil ? .secondary : .primary)
                    Button(L("고르기…"), action: choose)
                }
            }
            if let destination {
                LabeledContent(L("풀 위치")) {
                    Text(HomePath.abbreviate(destination.path, home: library.home)).lineLimit(2).truncationMode(.middle)
                }
            }
            Picker(L("파일 이름 인코딩"), selection: $encoding) {
                ForEach(Self.encodings, id: \.id) { Text($0.label).tag($0.id) }
            }
            if extracting {
                HStack { ProgressView().controlSize(.small); Text(L("푸는 중…")).foregroundStyle(.secondary) }
            }
        } footer: {
            Text(L("zip, 7z, rar, tar 등을 macOS 기본 bsdtar로 풉니다. 창에 압축 파일을 끌어다 놓아도 됩니다."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var resultSection: some View {
        Section(L("푼 내용")) {
            Text(topItems.prefix(8).joined(separator: "\n") + (topItems.count > 8 ? L("\n… 외 \(topItems.count - 8)개") : ""))
                .font(.callout.monospaced())
                .textSelection(.enabled)
        }
        Section(L("게임 등록")) {
            if candidates.isEmpty {
                Text(L("실행 파일(.exe)을 찾지 못했습니다. 폴더를 열어 확인한 뒤 게임 추가(⌘N)로 직접 고르세요."))
                    .foregroundStyle(.orange)
            } else {
                Picker(L("실행 파일"), selection: $exe) {
                    ForEach(candidates.prefix(12), id: \.relativePath) { c in
                        Text(c.relativePath.precomposedStringWithCanonicalMapping).tag(c.relativePath)
                    }
                }
                if ExeFinder.isAmbiguous(candidates) {
                    Text(L("후보가 비슷해 첫 번째를 골라 두었습니다. 맞는지 확인하세요.")).font(.caption).foregroundStyle(.orange)
                }
                TextField(L("제목"), text: $title)
                Picker(L("보틀"), selection: $bottle) {
                    ForEach(library.bottles, id: \.name) { Text("\($0.name) (\($0.renderer.rawValue))").tag($0.name) }
                }
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.message = L("게임 압축 파일(zip, 7z, rar 등)을 고르세요")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        use(url)
    }

    private func use(_ url: URL) {
        error = ArchiveExtractor.isArchive(url) ? nil : L("압축 파일이 아닙니다: \(url.lastPathComponent)")
        archive = url
        destination = library.archiveDestination(url)
    }

    private func extract() {
        guard let archive, let destination else { return }
        extracting = true
        error = nil
        Task {
            do {
                let result = try await library.extractArchive(archive, to: destination, encoding: encoding)
                extracted = destination
                topItems = ((try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? [])
                    .filter { !$0.hasPrefix(".") }.sorted().map(\.precomposedStringWithCanonicalMapping)
                candidates = result.candidates
                exe = result.candidates.first?.relativePath ?? ""
                title = result.title
            } catch {
                self.error = (error as? TequilaError)?.message ?? error.localizedDescription
            }
            extracting = false
        }
    }

    private func retry() {
        guard let extracted else { return }
        library.trashExtracted(extracted)
        self.extracted = nil
        candidates = []
        exe = ""
        if let archive { destination = library.archiveDestination(archive) }
        encoding = encoding == "cp932" ? "cp949" : "cp932"
    }

    private func add() {
        guard let extracted, !exe.isEmpty else { return }
        do {
            let game = try library.addGame(exe: extracted.appendingPathComponent(exe), title: title, bottle: bottle)
            onAdded(game)
            dismiss()
        } catch {
            self.error = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }
}
