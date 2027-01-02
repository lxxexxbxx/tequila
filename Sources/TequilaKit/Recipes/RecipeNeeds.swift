import Foundation

/// 레시피에 필요한데 아직 없는 것 하나
public struct RecipeNeed: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case kosmicKrisp, locale, dll, dxvk, mesa, webView2 }

    public var kind: Kind
    /// "Mesa 26.3.1"
    public var title: String
    /// 받을 크기. 받을 것이 없거나(설정) 모르면(WebView2) nil
    public var downloadSize: Int64?
    /// 받아 둔 파일이 있음
    public var downloaded: Bool
    /// 보틀의 프로그램을 껐다 켜야 적용됨
    public var restartsBottle: Bool

    public var id: String { kind.rawValue }

    /// "Mesa 26.3.1 (받기 66.3MB)"
    public var summary: String {
        switch kind {
        case .locale, .dll: return title
        case .webView2: return L("\(title) (받기 수백 MB)")
        default:
            if downloaded { return L("\(title) (받아 둔 파일 사용)") }
            return downloadSize.map { L("\(title) (받기 \(FileOps.formatBytes($0)))") } ?? L("\(title) (받기)")
        }
    }
}

/// 켜기 전에 확인한 결과
public struct RecipeCheck: Equatable, Sendable {
    public struct DifferentDXVK: Equatable, Sendable {
        public var current: String
        public var verified: String
    }

    /// 이 macOS보다 높은 것이 필요하면 그 앞 숫자
    public var unsupportedMacOS: Int?
    /// 없으면 켤 수 없는 것
    public var missing: [RecipeNeed] = []
    /// 켤 수는 있지만 확인한 버전과 다름. 한 번 물음
    public var differentDXVK: DifferentDXVK?
    /// 막지도 묻지도 않고 알리기만 하는 차이
    public var remarks: [String] = []

    public init() {}

    public var isReady: Bool { unsupportedMacOS == nil && missing.isEmpty }
    public var restartsBottle: Bool { missing.contains { $0.restartsBottle } }
}

/// 레시피의 `needs`와 지금 보틀을 견줌. 파일만 읽음
public struct RecipeNeeds: Sendable {
    let paths: Paths
    let macOSMajor: Int

    public init(paths: Paths, macOSMajor: Int = MacInfo.macOSMajor) {
        self.paths = paths
        self.macOSMajor = macOSMajor
    }

    /// 이 게임을 켜기 전에 볼 것. 레시피를 안 쓰면 nil, 써야 할 레시피가 없으면 던짐
    /// 상태 파일이 깨졌으면 막지 않음 (GameLaunch가 레시피 없이 켜며 경고함)
    public func check(_ game: GameProfile) throws -> (recipe: Recipe, check: RecipeCheck)? {
        guard let state = try? RecipeStateStore(paths: paths).load(), let entry = state.games[game.id], entry.enabled else { return nil }
        guard let recipe = RecipeStore(paths: paths).recipe(entry.recipe) else { throw RecipeLayer.missing(entry.recipe) }
        return (recipe, check(recipe, bottle: try BottleStore(paths: paths).load(game.bottle), accepted: state.accepted[game.id]))
    }

    /// accepted: 사용자가 그대로 쓰기로 한 DXVK 버전
    public func check(_ recipe: Recipe, bottle: BottleConfig, accepted: String?) -> RecipeCheck {
        let needs = recipe.needs
        var result = RecipeCheck()
        if let minimum = needs.minimumMacOS, minimum > macOSMajor { result.unsupportedMacOS = minimum }

        if let version = needs.kosmicKrisp, KosmicKrispManager.newestInstalled(paths: paths) == nil {
            result.missing.append(need(.kosmicKrisp, L("그래픽 드라이버 KosmicKrisp \(version)"), file: "kosmickrisp-\(version)-x86_64.zip", installed: nil, restarts: false))
        }
        if let version = needs.kosmicKrisp, let mine = RecipeLayer.kosmicKrispVersion(for: recipe, bottle: bottle, paths: paths), mine != version {
            result.remarks.append(L("확인한 버전은 KosmicKrisp \(version), 지금은 \(mine)입니다"))
        }
        if let locale = needs.locale {
            if bottle.locale?.isEmpty ?? true {
                result.missing.append(need(.locale, L("보틀 언어를 \(locale)로 바꾸기")))
            } else if bottle.locale != locale {
                result.remarks.append(L("확인한 보틀 언어는 \(locale), 지금은 \(bottle.locale ?? "")입니다"))
            }
        }
        let current = DllOverrides.merge([bottle.dllOverrides]), wanted = DllOverrides.merge([needs.dllOverrides])
        if wanted.keys.contains(where: { current[$0] == nil }) {
            result.missing.append(need(.dll, L("보틀에 DLL 설정 넣기")))
        }
        for (name, mode) in wanted.sorted(by: { $0.key < $1.key }) {
            if let mine = current[name], mine != mode { result.remarks.append(L("확인한 DLL 설정은 \(name)=\(mode), 지금은 \(name)=\(mine)입니다")) }
        }
        if let version = needs.dxvk {
            let driverReady = bottle.kosmicKrispVersion.map { FileOps.exists(paths.kosmicKrispICD($0)) } ?? false
            if bottle.renderer != .dxvk || !driverReady {
                result.missing.append(need(.dxvk, "DXVK \(version)", file: "dxvk-v\(version).tar.gz", installed: paths.dxvkDir(version)))
            } else if let mine = bottle.dxvkVersion, mine != version, mine != accepted {
                result.differentDXVK = .init(current: mine, verified: version)
            }
        }
        if let version = needs.mesa {
            if bottle.mesaVersion == nil {
                result.missing.append(need(.mesa, "Mesa \(version)", file: "mesa3d-\(version)-release-msvc.7z", installed: paths.mesaDir(version)))
            } else if let mine = bottle.mesaVersion, mine != version {
                result.remarks.append(L("확인한 버전은 Mesa \(version), 지금은 \(mine)입니다"))
            }
        }
        if needs.webView2, WebView2Installer.installedVersion(prefix: paths.prefixDir(bottle.name)) == nil {
            result.missing.append(need(.webView2, "Microsoft WebView2"))
        }
        return result
    }

    /// 보틀을 바꾸기 전에 알릴 것: 같은 보틀의 다른 게임과, 껐다 켤 프로그램
    public func impact(of check: RecipeCheck, on game: GameProfile) -> [String] {
        guard check.restartsBottle || check.differentDXVK != nil else { return [] }
        var lines: [String] = []
        let others = ((try? GameStore(paths: paths).all()) ?? [])
            .filter { $0.bottle == game.bottle && $0.id != game.id && !SteamClient.isSteamExe($0.exe) && RecipeScanner.isInstalled($0, paths: paths) }
        if !others.isEmpty {
            lines.append(L("\(game.bottle) 보틀의 다른 게임에도 적용됩니다: \(others.map(\.displayTitle).joined(separator: ", "))"))
        }
        var programs = ClientApp.known.filter { $0.isInstalled(in: game.bottle, paths: paths) }.map(\.name)
        if FileOps.exists(ClientCapture.hostPath(SteamClient.windowsExe, bottle: game.bottle, paths: paths)) { programs.insert("Steam", at: 0) }
        if !programs.isEmpty { lines.append(L("켜져 있으면 껐다 켭니다: \(programs.joined(separator: ", "))")) }
        return lines
    }

    private func need(_ kind: RecipeNeed.Kind, _ title: String, file: String? = nil, installed: URL? = nil, restarts: Bool = true) -> RecipeNeed {
        let size = file.flatMap { Self.sizes[$0] }
        let cached = file.flatMap { FileOps.fileSize(paths.downloadsDir.appendingPathComponent($0)) }
        let downloaded = (installed.map(FileOps.exists) ?? false) || (size != nil && cached == size)
        return RecipeNeed(kind: kind, title: title, downloadSize: size, downloaded: downloaded, restartsBottle: restarts)
    }

    /// 확인한 파일의 크기
    static let sizes: [String: Int64] = [
        "kosmickrisp-20261128_1-x86_64.zip": 2_330_212,
        "dxvk-v3.2.tar.gz": 28_386_167,
        "dxvk-v3.2-gplasync.tar.gz": 28_395_572,
        "mesa3d-26.3.1-release-msvc.7z": 66_270_373,
    ]

}
