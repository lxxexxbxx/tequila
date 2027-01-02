import AppKit
import SwiftUI
import TequilaKit

/// 세이브 폴더 하나의 상태
struct SaveFolderStatus: Identifiable {
    let folder: String
    let linked: Bool
    let items: [String]
    var id: String { folder }
}

extension Library {
    func runDoctor() async -> [DoctorCheck] {
        let paths = paths, runner = runner
        return await Task.detached { Doctor(paths: paths, runner: runner).run() }.value
    }

    func savesDir(_ bottle: String) -> URL { paths.savesDir(bottle) }

    func saveStatus(_ bottle: String) async -> [SaveFolderStatus] {
        let paths = paths
        return await Task.detached {
            let saves = SaveManager(paths: paths)
            let dir = saves.savesDir(bottle)
            return saves.linkStatus(bottle: bottle).map { folder, linked in
                let items = ((try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent(folder).path)) ?? [])
                    .filter { !$0.hasPrefix(".") }.sorted()
                return SaveFolderStatus(folder: folder, linked: linked, items: items)
            }
        }.value
    }

    /// `tequila saves`와 같음: 링크를 바로잡고 레지스트리 세이브를 가져온 뒤 다시 내보냄
    func syncSaves(_ bottle: String) {
        let paths = paths, runner = runner
        runBottleTask(bottle, title: L("세이브 확인·동기화"), keepOnSuccess: true) { r in
            let manager = BottleManager(paths: paths, runner: runner)
            let saves = SaveManager(paths: paths)
            guard saves.profileDir(bottle) != nil else {
                throw TequilaError.environment(L("보틀 \(bottle)에 prefix가 없습니다. prefix를 초기화하세요"))
            }
            let attached = try manager.attachSaves(bottle)
            let exported = try saves.exportRegistry(bottle: bottle)
            let linked = saves.linkStatus(bottle: bottle)
            let broken = linked.filter { !$0.linked }.map(\.folder)
            r.log(broken.isEmpty ? L("세이브 폴더 \(linked.count)개 모두 연결됨") : L("연결 안 됨: \(broken.joined(separator: ", "))"))
            if !attached.links.moved.isEmpty {
                r.log(L("prefix에 있던 \(attached.links.moved.joined(separator: ", ")) 내용을 세이브 폴더로 옮겼습니다"))
            }
            for conflict in attached.links.conflicts {
                r.log(L("세이브 폴더에 이미 있어 prefix 쪽을 휴지통으로 보냈습니다: \(conflict)"))
            }
            if !attached.registry.isEmpty { r.log(L("wine-user.reg에서 \(attached.registry.count)개 키를 보틀로 가져왔습니다")) }
            if exported.changed > 0 { r.log(L("보틀의 \(exported.changed)개 키를 wine-user.reg에 저장했습니다")) }
            r.log(exported.keys.isEmpty ? L("레지스트리 세이브: 없음") : L("레지스트리 세이브: ") + exported.keys.map { "HKCU\\\($0)" }.joined(separator: ", "))
        }
    }

    /// 보틀 환경을 적용한 셸이나 cmd를 터미널 앱에서 열기
    func openTerminal(_ bottle: String, _ command: TerminalCommand) {
        do {
            let script = try BottleManager(paths: paths, runner: runner).terminalScript(bottle: bottle, command: command)
            let file = paths.tmpDir.appendingPathComponent("\(command == .cmd ? "cmd" : "shell")-\(bottle).command")
            try FileManager.default.createDirectory(at: paths.tmpDir, withIntermediateDirectories: true)
            try Data(script.utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
            NSWorkspace.shared.open([file], withApplicationAt: terminal, configuration: .init()) { _, error in
                if let error { Task { @MainActor in self.report(error) } }
            }
        } catch {
            report(error)
        }
    }
}

/// 보틀 상세의 세이브 섹션
struct SavesSection: View {
    @Environment(Library.self) private var library
    let bottle: String
    let locked: Bool
    @State private var status: [SaveFolderStatus] = []

    var body: some View {
        Section {
            LabeledContent(L("폴더")) {
                Text(HomePath.abbreviate(library.savesDir(bottle).path, home: library.home)).textSelection(.enabled)
            }
            ForEach(status) { s in
                LabeledContent {
                    Text(s.items.isEmpty ? L("비어 있음") : s.items.prefix(6).joined(separator: ", ") + (s.items.count > 6 ? L(" 외 \(s.items.count - 6)개") : ""))
                        .lineLimit(2).foregroundStyle(.secondary)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: s.linked ? "link" : "link.badge.plus")
                            .foregroundStyle(s.linked ? .green : .orange)
                        Text(s.folder)
                    }
                }
                .help(s.linked ? L("prefix의 \(s.folder)가 세이브 폴더로 연결돼 있습니다") : L("연결이 끊겼습니다. 연결 확인을 누르세요"))
            }
            HStack {
                Button(L("세이브 폴더 열기")) { library.open(library.savesDir(bottle)) }
                Spacer()
                Button(L("연결 확인·레지스트리 동기화")) { library.syncSaves(bottle) }
                    .disabled(locked)
                    .help(L("링크를 바로잡고, wine-user.reg의 더 새로운 레지스트리 세이브를 가져온 뒤 다시 저장합니다"))
            }
        } header: {
            Text(L("세이브"))
        } footer: {
            Text(L("prefix의 AppData·Saved Games·Documents는 이 폴더에 있어 보틀을 초기화·삭제해도 남습니다. 윈도우에서 가져온 세이브는 같은 위치에 넣으세요 (예: AppData/LocalLow/<회사>/<게임>)."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .task(id: library.isBusy(bottle)) { status = await library.saveStatus(bottle) }
    }
}
