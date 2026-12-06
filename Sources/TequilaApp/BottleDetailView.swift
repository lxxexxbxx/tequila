import SwiftUI
import TequilaKit
import UniformTypeIdentifiers

struct BottleDetailView: View {
    @Environment(Library.self) private var library
    let bottle: BottleConfig
    @State private var usage: Int64?

    var body: some View {
        Form {
            Section {
                LabeledContent("런타임", value: bottle.runtime ?? "기본 런타임")
                LabeledContent("렌더러", value: bottle.renderer == .dxvk ? "DXVK \(bottle.dxvkVersion ?? "")" : "wined3d")
                LabeledContent("로케일", value: bottle.locale ?? "-")
                LabeledContent("디스크 사용량") {
                    if let usage {
                        Text(ByteCountFormatter.string(fromByteCount: usage, countStyle: .file))
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                LabeledContent("만든 날", value: bottle.createdAt.formatted(date: .abbreviated, time: .omitted))
            }
            if !bottle.env.isEmpty {
                Section("환경변수") {
                    ForEach(bottle.env.sorted { $0.key < $1.key }, id: \.key) { LabeledContent($0.key, value: $0.value) }
                }
            }
            if !bottle.dllOverrides.isEmpty {
                Section("DLL 오버라이드") {
                    ForEach(bottle.dllOverrides.sorted { $0.key < $1.key }, id: \.key) { LabeledContent($0.key, value: $0.value.isEmpty ? "끔" : $0.value) }
                }
            }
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
            Section("도구") {
                HStack {
                    Button("drive_c 열기") { library.open(library.driveC(bottle.name)) }
                    Button("winecfg") { library.runTool(.winecfg, bottle: bottle.name) }
                    Button("작업 관리자") { library.runTool(.taskmgr, bottle: bottle.name) }
                    Button("레지스트리") { library.runTool(.regedit, bottle: bottle.name) }
                    Spacer()
                    Button("모두 종료", role: .destructive) { library.killBottle(bottle.name) }
                        .help("이 보틀의 wineserver -k")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(bottle.name)
        .task { usage = await library.diskUsage(bottle.name) }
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
        .onAppear { bottle = library.bottles.first?.name ?? "" }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "exe") ?? .item]
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.paths.gamesDir
        panel.message = "게임 실행 파일(.exe)을 고르세요"
        guard panel.runModal() == .OK, let url = panel.url else { return }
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
