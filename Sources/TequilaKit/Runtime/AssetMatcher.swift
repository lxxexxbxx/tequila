import Foundation

public enum AssetMatch: Equatable, Sendable {
    case found(GitHubAsset)
    case none
    case ambiguous([GitHubAsset])

    public var asset: GitHubAsset? {
        if case .found(let a) = self { return a }
        return nil
    }
}

/// Gcenx/macOS_Wine_builds 릴리스에서 flavor에 맞는 asset을 고른다.
///
/// 2026-12-06 기준 실제 파일명: `wine-<flavor>-<태그>-macos-x64.tar.xz`
/// (예: wine-staging-11.23-macos-x64.tar.xz, wine-stable-11.0_1-macos-x64.tar.xz)
///
/// 매칭 규칙:
/// 1. 이름이 `wine-<flavor>-`로 시작하고 `.tar.xz`로 끝나는 asset이 후보 (대소문자 무시)
/// 2. 후보가 여럿이면 `macos` 또는 `osx`가 들어간 것만 남긴다
/// 3. 그래도 여럿이면 `x64`/`x86_64`가 들어간 것만 남긴다
/// 4. 하나가 남으면 선택, 여럿이면 모호함(사용자가 --asset으로 고른다)
///
/// gptk(Gcenx/game-porting-toolkit)는 `game-porting-toolkit-<버전>.tar.xz` 하나다.
public enum WineAssetMatcher {
    public static func match(_ assets: [GitHubAsset], flavor: WineFlavor) -> AssetMatch {
        let prefix = flavor == .gptk ? "game-porting-toolkit-" : "wine-\(flavor.rawValue)-"
        var candidates = assets.filter {
            let n = $0.name.lowercased()
            return n.hasPrefix(prefix) && n.hasSuffix(".tar.xz")
        }
        candidates = narrow(candidates) { $0.contains("macos") || $0.contains("osx") }
        candidates = narrow(candidates) { $0.contains("x64") || $0.contains("x86_64") }
        switch candidates.count {
        case 0: return .none
        case 1: return .found(candidates[0])
        default: return .ambiguous(candidates)
        }
    }

    /// 조건을 만족하는 것이 하나라도 있을 때만 걸러낸다.
    private static func narrow(_ list: [GitHubAsset], _ predicate: (String) -> Bool) -> [GitHubAsset] {
        guard list.count > 1 else { return list }
        let filtered = list.filter { predicate($0.name.lowercased()) }
        return filtered.isEmpty ? list : filtered
    }
}

/// Gcenx/DXVK-macOS 릴리스에서 prefix에 복사할 DLL 묶음을 고른다.
///
/// 2026-12-06 기준 파일명: `dxvk-macOS-async-<버전>.tar.gz`, `...-builtin.tar.gz`, `...-CrossOver.tar.gz`
/// builtin(Wine 내장 DLL 위치용)과 CrossOver 전용 빌드는 제외한다.
public enum DXVKAssetMatcher {
    /// `gplasync`면 Sikarugir-App/dxvk의 gplasync판(비동기 셰이더 컴파일)만, 아니면 기본판을 고른다
    public static func match(_ assets: [GitHubAsset], gplasync: Bool = false) -> AssetMatch {
        var candidates = assets.filter {
            let n = $0.name.lowercased()
            return n.hasPrefix("dxvk") && (n.hasSuffix(".tar.gz") || n.hasSuffix(".tar.xz"))
                && !n.contains("builtin") && !n.contains("crossover")
        }
        // Sikarugir-App/dxvk는 같은 버전의 gplasync판을 함께 올린다
        if gplasync {
            candidates = candidates.filter { $0.name.lowercased().contains("gplasync") }
        } else {
            let plain = candidates.filter { !$0.name.lowercased().contains("gplasync") }
            if !plain.isEmpty { candidates = plain }
        }
        switch candidates.count {
        case 0: return .none
        case 1: return .found(candidates[0])
        default: return .ambiguous(candidates)
        }
    }
}
