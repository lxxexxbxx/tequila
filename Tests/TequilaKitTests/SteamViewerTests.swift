import Foundation
import Testing
@testable import TequilaKit

@Suite("Steam 창 보기 (CEF 원격 디버깅)")
struct SteamViewerTests {
    @Test func argumentIsAddedOnceAndRemoved() {
        let profile = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: SteamClient.defaultArguments)
        #expect(!SteamViewer.isEnabled(profile))
        let on = SteamViewer.setEnabled(true, on: profile)
        #expect(on.args == SteamClient.defaultArguments + ["-cef-enable-debugging"])
        #expect(SteamViewer.setEnabled(true, on: on).args == on.args)
        #expect(SteamViewer.isEnabled(GameProfile(id: "s", bottle: "steam", exe: "x", args: ["-CEF-Enable-Debugging"])))
        #expect(SteamViewer.setEnabled(false, on: on).args == SteamClient.defaultArguments)
    }

    @Test func viewerSteamLaunchesWithOcclusionDisabled() {
        let plain = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: SteamClient.defaultArguments)
        #expect(SteamViewer.launchArguments(for: plain) == plain.args)
        let on = SteamViewer.setEnabled(true, on: plain)
        #expect(SteamViewer.launchArguments(for: on) == on.args + ["-cef-disable-occlusion"])
        // 이미 넣었으면 두 번 넣지 않는다
        let already = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe,
                                  args: ["-cef-enable-debugging", "-CEF-Disable-Occlusion"])
        #expect(SteamViewer.launchArguments(for: already) == already.args)
        // Steam이 아닌 게임은 건드리지 않는다
        let game = GameProfile(id: "g", bottle: "steam", exe: #"C:\Games\Game.exe"#, args: ["-cef-enable-debugging"])
        #expect(SteamViewer.launchArguments(for: game) == game.args)
    }

    @Test func flagFileCountsAsEnabledAndIsTrashedWhenTurnedOff() throws {
        let home = try TempHome()
        let steamDir = home.url.appendingPathComponent("Steam", isDirectory: true)
        try FileManager.default.createDirectory(at: steamDir, withIntermediateDirectories: true)
        let profile = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: SteamClient.defaultArguments)
        #expect(!SteamViewer.isEnabled(profile, steamDirectory: steamDir))
        #expect(try SteamViewer.removeFlagFile(in: steamDir) == false)

        // 인자가 없어도 플래그 파일이 있으면 Steam은 포트를 연다
        try Data().write(to: SteamViewer.flagFile(in: steamDir))
        #expect(SteamViewer.isEnabled(profile, steamDirectory: steamDir))
        #expect(try SteamViewer.removeFlagFile(in: steamDir))
        #expect(!FileOps.exists(SteamViewer.flagFile(in: steamDir)))
        #expect(!SteamViewer.isEnabled(profile, steamDirectory: steamDir))
    }

    @Test func pagesDecodeAndFilter() throws {
        // CEF /json/list 모양 (Steam 2026-12 기준)
        let json = """
        [
          {"id":"A","type":"page","title":"SharedJSContext","url":"https://steamloopback.host/index.html",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/A"},
          {"id":"B","type":"page","title":"Sign in to Steam","url":"https://steamloopback.host/index.html?login",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/B"},
          {"id":"C","type":"page","title":"Steam","url":"https://steamloopback.host/routes/library",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/C"},
          {"id":"D","type":"service_worker","title":"sw","url":"https://steamloopback.host/sw.js"},
          {"id":"E","type":"page","title":"열려 있는 다른 디버거","url":"about:blank"},
          {"id":"F","type":"page","title":"Library Supernav","url":"about:blank?createflags=4538634",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/F"},
          {"id":"G","type":"page","title":"Steam Root Menu","url":"about:blank?createflags=4538634",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/G"},
          {"id":"H","type":"page","title":"data:text/html,&lt;body&gt;","url":"data:text/html,%3Cbody%3E",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/H"},
          {"id":"I","type":"page","title":"친구 목록","url":"about:blank?createflags=18",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/I"},
          {"id":"J","type":"page","title":"SP Overlay: 240/1114126/0","url":"about:blank?createflags=4354&pid=240&browser=1114126",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/J"},
          {"id":"K","type":"page","title":"친구 목록","url":"about:blank?createflags=18&minwidth=226&pid=240&browser=1114126",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/K"},
          {"id":"L","type":"page","title":"","url":"",
           "webSocketDebuggerUrl":"ws://localhost:8080/devtools/page/L"}
        ]
        """
        let pages = try JSONDecoder().decode([SteamViewer.Page].self, from: Data(json.utf8))
        #expect(SteamViewer.looksLikeSteam(pages))
        // 메인 Steam 창이 먼저, 공용 컨텍스트·서비스 워커·웹소켓 없는 대상·숨은 팝업(메뉴, Supernav, data:)·
        // 게임 안 오버레이(pid가 게임)·주소 없는 페이지는 뺀다
        #expect(SteamViewer.viewable(pages).map(\.id) == ["C", "B", "I"])
        #expect(!SteamViewer.isGameOverlay(url: "about:blank?createflags=274&minwidth=1010&pid=0&browser=-1"))
        #expect(pages[1].socketURL?.absoluteString == "ws://127.0.0.1:8080/devtools/page/B")
        #expect(!SteamViewer.looksLikeSteam([SteamViewer.Page(id: "x", type: "page", title: "Vite", url: "http://localhost:8080/")]))
    }

    @Test func silentIsDefaultAndCanBeToggled() {
        let client = SteamClient(bottle: "steam", paths: Paths(home: URL(fileURLWithPath: "/tmp/x")), runner: FakeProcessRunner())
        // 등록된 프로필이 없으면 창 없이 켠다
        #expect(SteamClient.isSilent(client.launchProfile(among: [])))
        let registered = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: ["-no-cef-sandbox"])
        #expect(!SteamClient.isSilent(registered))
        let on = registered.settingArgument(SteamClient.silentArgument, true)
        #expect(on.args == ["-no-cef-sandbox", "-silent"])
        #expect(on.settingArgument("-SILENT", true).args.count == on.args.count)
        #expect(on.settingArgument(SteamClient.silentArgument, false).args == ["-no-cef-sandbox"])
    }

    @Test func openMainProfileAsksRunningSteam() {
        let client = SteamClient(bottle: "steam", paths: Paths(home: URL(fileURLWithPath: "/tmp/x")), runner: FakeProcessRunner())
        let registered = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: ["-silent"])
        let open = client.openMainProfile(among: [registered])
        #expect(open.exe == SteamClient.windowsExe && open.args == ["steam://open/main"] && open.id != registered.id)
    }

    @Test func shutdownProfileUsesSteamWithShutdownOnly() {
        let client = SteamClient(bottle: "steam", paths: Paths(home: URL(fileURLWithPath: "/tmp/x")), runner: FakeProcessRunner())
        let registered = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: ["-cef-enable-debugging"])
        let shutdown = client.shutdownProfile(among: [registered])
        #expect(shutdown.exe == SteamClient.windowsExe && shutdown.args == ["-shutdown"])
        // 등록된 Steam 프로필의 마지막 실행 시각을 건드리지 않게 다른 id
        #expect(shutdown.id != registered.id)
    }

    @Test func waitSurvivesSteamRestart() throws {
        let f = try SteamClientTests.Fixture()
        f.running = true
        try f.writeLog(["\(SteamClientTests.stamp()) Client version: 1", "\(SteamClientTests.stamp()) [ None ] SetLoginState: WaitingForCredentials - OK"])
        var seen: [SteamClient.Status] = []
        let result = f.client.waitUntilReady(timeout: 5, pollInterval: 0.01, startupGrace: 2) { status in
            seen.append(status)
            switch status {
            case .loggingIn("WaitingForCredentials"):
                f.running = false // 창 보기를 켜려고 Steam을 껐다
            case .notRunning:
                f.running = true // 다시 켜서 로그인
                try? f.writeLog(["\(SteamClientTests.stamp()) Client version: 1", "\(SteamClientTests.stamp()) [ X ] SetLoginState: Success - OK"])
            default: break
            }
        }
        #expect(result == .ready)
        #expect(seen == [.loggingIn("WaitingForCredentials"), .notRunning, .ready])
    }

    @Test func waitGivesUpWhenSteamStaysOff() throws {
        let f = try SteamClientTests.Fixture()
        f.running = true
        try f.writeLog(["\(SteamClientTests.stamp()) Client version: 1"])
        let result = f.client.waitUntilReady(timeout: 5, pollInterval: 0.01, startupGrace: 0.05) { status in
            if status == .loggingIn(nil) { f.running = false }
        }
        #expect(result == .notRunning)
    }

    @Test func prepareReportsNotRunningOnce() throws {
        let f = try SteamClientTests.Fixture()
        var seen: [SteamClient.Status] = []
        var polls = 0
        _ = try? f.client.prepare(
            among: [], timeout: 5, pollInterval: 0.01,
            start: { _ in },
            onChange: { status in
                seen.append(status)
                polls += 1
                if polls == 1 {
                    // 켜는 데 시간이 걸린다: 첫 확인에서는 아직 꺼져 있다
                    DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) {
                        f.running = true
                        try? f.writeLog(["\(SteamClientTests.stamp()) Client version: 1", "\(SteamClientTests.stamp()) [ X ] SetLoginState: Success - OK"])
                    }
                }
            }
        )
        #expect(seen.first == .notRunning)
        #expect(seen.filter { $0 == .notRunning }.count == 1)
        #expect(seen.last == .ready)
    }
}

/// 실제 CDP 서버로 확인 (기본 건너뜀): TEQUILA_CDP_PAGE에 페이지 웹소켓 주소를 주면 돈다.
/// 예: 임시 프로필의 헤드리스 Chrome에 글 칸 하나를 띄우고 그 페이지 주소를 넘긴다
@Suite("CDP 연결 (실제 서버)")
struct CDPSessionLiveTests {
    static let page = ProcessInfo.processInfo.environment["TEQUILA_CDP_PAGE"].flatMap(URL.init(string:))

    @Test(.enabled(if: page != nil)) func screenshotClickAndType() async throws {
        let session = CDPSession(url: Self.page!)
        let png = try await session.screenshot()
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        try await session.click(x: 40, y: 20)
        try await session.insertText("hello 한글")
        try await session.press(.backspace)
        let data = try await session.call("Runtime.evaluate", ["expression": "document.querySelector('input').value", "returnByValue": true])
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let value = ((object?["result"] as? [String: Any])?["result"] as? [String: Any])?["value"] as? String
        #expect(value == "hello 한")
        await session.close()
        #expect(await session.isClosed)
        await #expect(throws: (any Error).self) { try await session.screenshot() }
    }
}
