import Foundation
import Testing
@testable import TequilaKit

@Suite("검증한 버전 고정")
struct PinnedTests {
    @Test("GitHub digest가 없으면 검증한 버전의 sha256과 대조함")
    func checksumFallsBackToPinned() {
        let url = "https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.23/wine-staging-11.23-macos-x64.tar.xz"
        let plain = GitHubAsset(name: "wine-staging-11.23-macos-x64.tar.xz", size: 1, browserDownloadURL: url)
        #expect(Pinned.expectedSHA256(for: plain) == "a0ed1eb91bdb90e255c62c4ad60521ac4b7b88bbb8759775c61d8921ef5eed63")
        let withDigest = GitHubAsset(name: plain.name, size: 1, browserDownloadURL: url, digest: "sha256:abc")
        #expect(Pinned.expectedSHA256(for: withDigest) == "abc")
        #expect(Pinned.expectedSHA256(for: GitHubAsset(name: "other.tar.xz", size: 1, browserDownloadURL: "https://x/other.tar.xz")) == nil)
    }

    @Test("KosmicKrisp는 더 새 릴리스가 있어도 검증한 버전을 고르고, 없으면 최신")
    func kosmicKrispPrefersPinned() {
        func release(_ tag: String, _ date: String) -> GitHubRelease {
            GitHubRelease(tagName: tag, publishedAt: date,
                          assets: [GitHubAsset(name: KosmicKrispManager.assetName, size: 1, browserDownloadURL: "x")])
        }
        #expect(KosmicKrispManager.pick([release("20270101", "2027-01-01T00:00:00Z"), release(Pinned.kosmicKrisp, "2026-12-04T00:00:00Z")])?.tagName == Pinned.kosmicKrisp)
        #expect(KosmicKrispManager.pick([release("20270101", "2027-01-01T00:00:00Z")])?.tagName == "20270101")
    }

    @Test("Mesa는 더 새 릴리스가 있어도 검증한 버전을 고르고, 없으면 최신")
    func mesaPrefersPinned() {
        func release(_ tag: String) -> GitHubRelease {
            GitHubRelease(tagName: tag, name: tag, draft: false, prerelease: false, publishedAt: nil,
                          assets: [GitHubAsset(name: MesaComponent.assetName(tag: tag), size: 1, browserDownloadURL: "x")])
        }
        #expect(MesaManager.pick([release("26.4.0"), release(Pinned.mesa)])?.0.tagName == Pinned.mesa)
        #expect(MesaManager.pick([release("26.4.0")])?.0.tagName == "26.4.0")
    }
}

@Suite("설정 파일의 Mesa·WebView2")
struct SetupExtrasTests {
    @Test("켠 것만 쓰고, 예전 파일(키 없음)은 꺼진 것으로 읽음")
    func roundTripAndOldFiles() throws {
        let on = SetupFile.BottleSetup(name: "stove", mesa: true, webView2: true)
        let data = try JSONEncoder().encode(on)
        #expect(try JSONDecoder().decode(SetupFile.BottleSetup.self, from: data) == on)
        let off = try JSONEncoder().encode(SetupFile.BottleSetup(name: "jp"))
        let text = String(decoding: off, as: UTF8.self)
        #expect(!text.contains("mesa") && !text.contains("webView2"))
        let old = try JSONDecoder().decode(SetupFile.BottleSetup.self, from: Data(#"{"name":"jp","renderer":"dxvk"}"#.utf8))
        #expect(!old.mesa && !old.webView2)
    }
}
