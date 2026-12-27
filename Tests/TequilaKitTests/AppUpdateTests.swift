import Foundation
import Testing
@testable import TequilaKit

@Suite("새 버전 확인")
struct AppUpdateTests {
    func release(_ tag: String, draft: Bool = false, prerelease: Bool = false) -> GitHubRelease {
        GitHubRelease(tagName: tag, draft: draft, prerelease: prerelease, assets: [])
    }

    @Test("높은 버전이 있으면 그 버전을 알림")
    func newerRelease() {
        #expect(AppUpdate.newer(than: "0.2.0", in: [release("v0.2.0"), release("v0.3.0")])?.version == "0.3.0")
    }

    @Test("같거나 낮은 버전만 있으면 알리지 않음")
    func nothingNewer() {
        #expect(AppUpdate.newer(than: "0.3.0", in: [release("v0.3.0"), release("v0.2.9")]) == nil)
        #expect(AppUpdate.newer(than: "0.3.0", in: []) == nil)
    }

    @Test("숫자로 비교함: 0.10은 0.9보다 높고 0.3과 0.3.0은 같음")
    func numericOrder() {
        #expect(AppUpdate.newer(than: "0.9.0", in: [release("v0.10.0")])?.version == "0.10.0")
        #expect(AppUpdate.newer(than: "0.3", in: [release("v0.3.0")]) == nil)
    }

    @Test("초안과 시험 버전, 버전 번호가 아닌 태그는 건너뜀")
    func skipsUnfinished() {
        let releases = [release("v0.9.0", draft: true), release("v0.8.0", prerelease: true), release("nightly"), release("v0.4.0")]
        #expect(AppUpdate.newer(than: "0.3.0", in: releases)?.version == "0.4.0")
    }

    @Test("받는 곳은 그 버전의 페이지")
    func page() {
        #expect(AppUpdate.newer(than: "0.2.0", in: [release("v0.3.0")])?.page.absoluteString
            == "https://github.com/lxxexxbxx/tequila/releases/tag/v0.3.0")
    }

    @Test("하루에 한 번만 저절로 확인하고, 시계가 뒤로 가도 막히지 않음")
    func onceADay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(AppUpdate.isDue(last: nil, now: now))
        #expect(!AppUpdate.isDue(last: now.addingTimeInterval(-3600), now: now))
        #expect(AppUpdate.isDue(last: now.addingTimeInterval(-86_400), now: now))
        #expect(AppUpdate.isDue(last: now.addingTimeInterval(86_400), now: now))
    }
}
