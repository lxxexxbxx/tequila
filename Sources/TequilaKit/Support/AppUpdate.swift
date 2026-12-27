import Foundation

/// GitHub 릴리스에서 찾은 새 버전. 앱은 알리기만 하고, 받는 것은 사용자가 그 페이지에서 함
public struct AppUpdate: Equatable, Sendable {
    public static let owner = "lxxexxbxx"
    public static let repo = "tequila"

    public let version: String
    /// 그 버전의 릴리스 페이지
    public let page: URL

    /// `current`보다 높은 정식 버전 중 가장 높은 것
    public static func newer(than current: String, in releases: [GitHubRelease]) -> AppUpdate? {
        guard let installed = numbers(current) else { return nil }
        let candidates = releases.filter { !$0.draft && !$0.prerelease }.compactMap { release in
            numbers(release.version).map { (release, $0) }
        }
        guard let (release, found) = candidates.max(by: { isLower($0.1, $1.1) }), isLower(installed, found),
              let page = URL(string: "https://github.com/\(owner)/\(repo)/releases/tag")?.appendingPathComponent(release.tagName)
        else { return nil }
        return AppUpdate(version: release.version, page: page)
    }

    /// 저절로 확인할 때가 됐는가 (하루 한 번). 마지막 확인이 미래면 시계가 바뀐 것이라 다시 봄
    public static func isDue(last: Date?, now: Date = Date()) -> Bool {
        guard let last else { return true }
        return !(0..<86_400).contains(now.timeIntervalSince(last))
    }

    public static func check(current: String, github: GitHubReleaseClient = GitHubReleaseClient()) throws -> AppUpdate? {
        newer(than: current, in: try github.releases(owner: owner, repo: repo, perPage: 20))
    }

    /// "0.10.2" → [0, 10, 2]. 숫자와 점만 있는 버전 번호가 아니면 nil
    private static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        return parts.contains(nil) ? nil : parts.compactMap { $0 }
    }

    private static func isLower(_ a: [Int], _ b: [Int]) -> Bool {
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x < y }
        }
        return false
    }
}
