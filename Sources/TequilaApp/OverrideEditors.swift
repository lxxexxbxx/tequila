import SwiftUI
import TequilaKit

/// 환경변수 목록 편집 (보틀·게임 공용). 같은 이름으로 다시 추가하면 값을 바꿈
struct EnvEditor: View {
    let env: [String: String]
    /// 레시피가 주는 값 (흐리게 보여 주고, 같은 이름을 직접 정하면 그 값이 이김)
    var recipe: [String: String] = [:]
    let onChange: ([String: String]) -> Void
    @State private var input = ""
    @State private var error: String?

    var body: some View {
        ForEach(env.sorted { $0.key < $1.key }, id: \.key) { item in
            HStack {
                Text(item.key).font(.callout.monospaced())
                Spacer()
                Text(item.value).font(.callout.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Button { remove(item.key) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).help(L("지우기"))
            }
        }
        ForEach(recipe.sorted { $0.key < $1.key }, id: \.key) { item in
            RecipeRow(name: item.key, value: item.value, overridden: env[item.key] != nil)
        }
        HStack {
            TextField(L("추가"), text: $input, prompt: Text("KEY=VALUE"))
                .font(.callout.monospaced())
                .onSubmit(add)
            Button(L("추가"), action: add).disabled(input.isEmpty)
        }
        if let warning { Text(warning).font(.caption).foregroundStyle(.orange) }
        if let error { Text(error).font(.caption).foregroundStyle(.red) }
    }

    private var warning: String? {
        let key = input.split(separator: "=", maxSplits: 1).first.map(String.init) ?? ""
        switch key {
        case "WINEDLLOVERRIDES": return L("WINEDLLOVERRIDES는 DLL 오버라이드·렌더러 설정과 합쳐집니다 (같은 DLL은 이 값이 이김). 아래 DLL 오버라이드를 권장합니다")
        case "WINEPREFIX": return L("WINEPREFIX를 바꾸면 이 보틀의 prefix 대신 다른 경로를 씁니다")
        default: return nil
        }
    }

    private func add() {
        do {
            let (k, v) = try EnvironmentKey.parseAssignment(input.trimmingCharacters(in: .whitespaces))
            var changed = env
            changed[k] = v
            onChange(changed)
            input = ""
            error = nil
        } catch {
            self.error = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }

    private func remove(_ key: String) {
        var changed = env
        changed[key] = nil
        onChange(changed)
    }
}

/// 레시피에서 온 값 한 줄. 고칠 수 없음
private struct RecipeRow: View {
    let name: String
    let value: String
    let overridden: Bool

    var body: some View {
        HStack {
            Text(name).font(.callout.monospaced())
            Spacer()
            Text(value).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                .strikethrough(overridden)
            Text(overridden ? L("직접 바꾼 값 사용") : L("레시피")).font(.caption)
        }
        .foregroundStyle(.secondary)
    }
}

/// DLL 오버라이드 편집. renderer는 렌더러가 넣는 값 (흐리게 보여 주고, 같은 이름을 직접 정하면 그 값이 이김)
struct DllEditor: View {
    let overrides: [String: String]
    var renderer: [String: String] = [:]
    var rendererName = ""
    /// 레시피가 주는 값
    var recipe: [String: String] = [:]
    let onChange: ([String: String]) -> Void
    @State private var name = ""
    @State private var mode = "n,b"
    @State private var error: String?

    static let modes: [(value: String, label: String)] = [
        ("n,b", L("n,b: 게임 폴더 것 먼저")),
        ("n", L("n: 게임 폴더 것만")),
        ("b", L("b: Wine 것만")),
        ("b,n", L("b,n: Wine 것 먼저")),
        ("", L("끔: 불러오지 않음")),
    ]

    var body: some View {
        ForEach(overrides.sorted { $0.key < $1.key }, id: \.key) { item in
            HStack {
                Text(item.key).font(.callout.monospaced())
                Spacer()
                Picker("", selection: Binding(get: { item.value }, set: { set(item.key, $0) })) {
                    ForEach(Self.modes, id: \.value) { Text($0.label).tag($0.value) }
                    if !Self.modes.contains(where: { $0.value == item.value }) { Text(item.value).tag(item.value) }
                }
                .labelsHidden().fixedSize()
                Button { set(item.key, nil) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).help(L("지우기"))
            }
        }
        ForEach(renderer.sorted { $0.key < $1.key }.filter { overrides[$0.key] == nil }, id: \.key) { item in
            HStack {
                Text(item.key).font(.callout.monospaced())
                Spacer()
                Text(L("\(item.value.isEmpty ? L("끔") : item.value) (렌더러 \(rendererName))")).font(.callout)
            }
            .foregroundStyle(.secondary)
        }
        ForEach(recipe.sorted { $0.key < $1.key }, id: \.key) { item in
            RecipeRow(name: item.key, value: item.value.isEmpty ? L("끔") : item.value, overridden: DllOverrides.merge([overrides])[item.key] != nil)
        }
        HStack {
            TextField(L("추가"), text: $name, prompt: Text(L("DLL 이름 (예: d3d9, xinput1_3)")))
                .font(.callout.monospaced())
                .onSubmit(add)
            Picker("", selection: $mode) {
                ForEach(Self.modes, id: \.value) { Text($0.label).tag($0.value) }
            }
            .labelsHidden().fixedSize()
            Button(L("추가"), action: add).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        if let error { Text(error).font(.caption).foregroundStyle(.red) }
    }

    private func set(_ dll: String, _ value: String?) {
        var changed = overrides
        changed[dll] = value
        onChange(changed)
    }

    private func add() {
        do {
            let (dll, m) = try DllOverrides.parseAssignment("\(name)=\(mode)")
            set(dll, m)
            name = ""
            error = nil
        } catch {
            self.error = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }
}

/// 실행 인자 한 줄. 입력을 마칠 때 나눠 저장함 (공백이 든 인자는 따옴표로)
struct ArgumentsField: View {
    let args: [String]
    let onChange: ([String]) -> Void
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        TextField(L("실행 인자"), text: $text, prompt: Text(L("예: -windowed \"-name=두 단어\"")))
            .font(.callout.monospaced())
            .onAppear { text = ArgumentLine.join(args) }
            .onChange(of: args) { text = ArgumentLine.join(args) }
            .onSubmit(save)
            .onDisappear(perform: save)
        if let error { Text(error).font(.caption).foregroundStyle(.red) }
    }

    private func save() {
        do {
            let parsed = try ArgumentLine.split(text)
            error = nil
            if parsed != args { onChange(parsed) }
        } catch {
            self.error = (error as? TequilaError)?.message ?? error.localizedDescription
        }
    }
}
