import Foundation

/// WINEDLLOVERRIDES 병합과 직렬화.
public enum DllOverrides {
    /// DLL 이름 정규화: 소문자, 앞뒤 공백 제거, .dll 확장자 제거.
    public static func normalize(_ name: String) -> String {
        var n = name.trimmingCharacters(in: .whitespaces).lowercased()
        if n.hasSuffix(".dll") { n.removeLast(4) }
        return n
    }

    /// 앞 딕셔너리를 뒤 딕셔너리가 덮어쓴다.
    public static func merge(_ layers: [[String: String]]) -> [String: String] {
        var result: [String: String] = [:]
        for layer in layers {
            for (name, mode) in layer {
                let key = normalize(name)
                guard !key.isEmpty else { continue }
                result[key] = mode.replacingOccurrences(of: " ", with: "")
            }
        }
        return result
    }

    /// `이름=모드`를 `;`로 잇는다. 같은 모드끼리 묶지 않고 이름 순으로 정렬해 결과가 항상 같다.
    public static func serialize(_ overrides: [String: String]) -> String {
        overrides.keys.sorted().map { "\($0)=\(overrides[$0]!)" }.joined(separator: ";")
    }

    /// `WINEDLLOVERRIDES` 문자열을 이름 → 모드로 나눈다. Wine 형식 그대로 `;`로 항목을, 항목 안에서는 첫 `=`로
    /// 이름들과 모드를 가르고, 이름은 `,`로 여럿 쓸 수 있다 (`d3d11,dxgi=n,b;mscoree=`). `=`이 없는 항목은 건너뛴다
    public static func parse(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for entry in text.split(separator: ";") {
            guard let eq = entry.firstIndex(of: "=") else { continue }
            let mode = String(entry[entry.index(after: eq)...]).replacingOccurrences(of: " ", with: "")
            for name in entry[..<eq].split(separator: ",") {
                let key = normalize(String(name))
                if !key.isEmpty { result[key] = mode }
            }
        }
        return result
    }

    /// CLI 인자 "d3d11=n,b"를 나눈다. 모드는 비어 있어도 된다 (비활성).
    public static func parseAssignment(_ text: String) throws -> (name: String, mode: String) {
        guard let eq = text.firstIndex(of: "=") else {
            throw TequilaError.user("이름=모드 형식이 아닙니다: '\(text)' (예: d3d11=n,b)")
        }
        let name = normalize(String(text[..<eq]))
        let mode = String(text[text.index(after: eq)...]).replacingOccurrences(of: " ", with: "")
        guard !name.isEmpty, !name.contains(";"), !name.contains("=") else {
            throw TequilaError.user("DLL 이름이 잘못됐습니다: '\(text)'")
        }
        let allowed = Set(["", "n", "b", "n,b", "b,n"])
        guard allowed.contains(mode) else {
            throw TequilaError.user("DLL 모드가 잘못됐습니다: '\(mode)' (n, b, n,b, b,n 또는 빈 값)")
        }
        return (name, mode)
    }
}

/// 환경변수 합성에 들어가는 값들.
public struct EnvironmentLayers: Sendable, Equatable {
    /// 1. 현재 프로세스 환경
    public var inherited: [String: String]
    /// 2. WINEPREFIX 경로
    public var prefix: String
    /// 3. LANG, LC_ALL
    public var locale: String?
    /// 4. 렌더러가 요구하는 DLL 오버라이드와 환경변수
    public var rendererDllOverrides: [String: String]
    public var rendererEnv: [String: String]
    /// 4-1. 실행 파일 폴더에 든 MSVC 런타임 (`AppLocalRuntime`). 보틀·게임 설정이 덮어쓴다
    public var appLocalDllOverrides: [String: String]
    /// 5. 보틀 설정
    public var bottleEnv: [String: String]
    public var bottleDllOverrides: [String: String]
    /// 5-1. 레시피 (`RecipeLayer`)
    public var recipeEnv: [String: String]
    public var recipeDllOverrides: [String: String]
    /// 6. 게임 프로필
    public var gameEnv: [String: String]
    public var gameDllOverrides: [String: String]
    /// 7. CLI 인자
    public var cliEnv: [String: String]
    public var debug: Bool

    public init(
        inherited: [String: String],
        prefix: String,
        locale: String? = nil,
        rendererDllOverrides: [String: String] = [:],
        rendererEnv: [String: String] = [:],
        appLocalDllOverrides: [String: String] = [:],
        bottleEnv: [String: String] = [:],
        bottleDllOverrides: [String: String] = [:],
        recipeEnv: [String: String] = [:],
        recipeDllOverrides: [String: String] = [:],
        gameEnv: [String: String] = [:],
        gameDllOverrides: [String: String] = [:],
        cliEnv: [String: String] = [:],
        debug: Bool = false
    ) {
        self.inherited = inherited
        self.prefix = prefix
        self.locale = locale
        self.rendererDllOverrides = rendererDllOverrides
        self.rendererEnv = rendererEnv
        self.appLocalDllOverrides = appLocalDllOverrides
        self.bottleEnv = bottleEnv
        self.bottleDllOverrides = bottleDllOverrides
        self.recipeEnv = recipeEnv
        self.recipeDllOverrides = recipeDllOverrides
        self.gameEnv = gameEnv
        self.gameDllOverrides = gameDllOverrides
        self.cliEnv = cliEnv
        self.debug = debug
    }
}

public struct ComposedEnvironment: Sendable, Equatable {
    public var variables: [String: String]
    public var warnings: [String]
    /// 상속 환경에서 지운 WINE* 변수 이름
    public var removedInherited: [String]

    /// 로그에 남길 변수: WINE*, LANG, LC_*, 렌더러 설정(DXVK_*, VK_*, VKD3D_*, MVK_* 등). 나머지 상속 환경은 남기지 않는다
    public var loggedVariables: [(key: String, value: String)] {
        variables
            .filter { key, _ in
                key == "LANG" || ["WINE", "LC_", "DXVK_", "VK_", "VKD3D_", "TEQUILA_VK_", "MVK_", "GALLIUM_", "MESA_"].contains { key.hasPrefix($0) }
            }
            .sorted { $0.key < $1.key }
            .map { ($0.key, $0.value) }
    }
}

/// 설정 값들을 합쳐 실행 환경을 만든다. 파일이나 프로세스에 접근하지 않는 순수 함수.
///
/// 뒤 단계가 앞 단계를 덮어쓴다.
/// 1. 상속 환경에서 WINE*로 시작하는 변수를 모두 제거
/// 2. WINEPREFIX, WINEDEBUG=-all
/// 3. locale → LANG, LC_ALL
/// 4~7. 렌더러 → 앱 폴더 MSVC 런타임 → 보틀 → 레시피 → 게임 → --env 순으로 DLL 오버라이드를 합쳐 WINEDLLOVERRIDES 한 줄로.
///    env에 직접 쓴 WINEDLLOVERRIDES(보틀 env, 게임 env, --env)도 그 단계의 오버라이드로 읽어 합친다 (통째로 바꾸지 않는다)
/// 4. 렌더러 env (d3dmetal의 ROSETTA_ADVERTISE_AVX)
/// 5. 보틀 env
/// 6. 레시피 env, 게임 env
/// 7. --debug(WINEDEBUG=err+all,warn+module), 그다음 --env (명시한 --env가 --debug보다 우선)
public enum EnvironmentBuilder {
    public static let defaultDebug = "-all"
    public static let verboseDebug = "err+all,warn+module"

    public static func build(_ layers: EnvironmentLayers) -> ComposedEnvironment {
        let warnings: [String] = []

        // 1
        let removed = layers.inherited.keys.filter { $0.hasPrefix("WINE") }.sorted()
        var env = layers.inherited.filter { !$0.key.hasPrefix("WINE") }

        // 2
        env["WINEPREFIX"] = layers.prefix
        env["WINEDEBUG"] = defaultDebug

        // 3
        if let locale = layers.locale, !locale.isEmpty {
            env["LANG"] = locale
            env["LC_ALL"] = locale
        }

        // 4~7 DLL 오버라이드. env의 WINEDLLOVERRIDES는 같은 단계 dllOverrides 뒤에 합친다
        func envOverrides(_ layer: [String: String]) -> [String: String] {
            layer["WINEDLLOVERRIDES"].map(DllOverrides.parse) ?? [:]
        }
        let overrides = DllOverrides.merge([
            layers.rendererDllOverrides, layers.appLocalDllOverrides,
            layers.bottleDllOverrides, envOverrides(layers.bottleEnv),
            layers.recipeDllOverrides,
            layers.gameDllOverrides, envOverrides(layers.gameEnv),
            envOverrides(layers.cliEnv),
        ])

        // 4 렌더러 env, 5, 6 env
        env.merge(layers.rendererEnv) { _, new in new }
        env.merge(layers.bottleEnv) { _, new in new }
        env.merge(layers.recipeEnv) { _, new in new }
        env.merge(layers.gameEnv) { _, new in new }

        // 7
        if layers.debug {
            env["WINEDEBUG"] = verboseDebug
        }
        env.merge(layers.cliEnv) { _, new in new }

        if overrides.isEmpty {
            env.removeValue(forKey: "WINEDLLOVERRIDES")
        } else {
            env["WINEDLLOVERRIDES"] = DllOverrides.serialize(overrides)
        }

        return ComposedEnvironment(variables: env, warnings: warnings, removedInherited: removed)
    }
}
