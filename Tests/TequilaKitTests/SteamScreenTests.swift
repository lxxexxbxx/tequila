import Foundation
import Testing
@testable import TequilaKit

@Suite("Windows 화면 (Steam 스크린캐스트·입력)")
struct SteamScreenTests {
    @Test func frameDecodes() throws {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let params = """
        {"data":"\(jpeg.base64EncodedString())","sessionId":7,
         "metadata":{"offsetTop":0,"pageScaleFactor":1,"deviceWidth":1280,"deviceHeight":800,"scrollOffsetX":0,"scrollOffsetY":0,"timestamp":1.5}}
        """
        let frame = try #require(SteamScreen.Frame.decode(CDPSession.Event(method: "Page.screencastFrame", params: Data(params.utf8))))
        #expect(frame.sessionId == 7)
        #expect(frame.jpeg == jpeg)
        #expect(frame.cssSize == CGSize(width: 1280, height: 800))
        #expect(SteamScreen.Frame.decode(CDPSession.Event(method: "Page.loadEventFired", params: Data(params.utf8))) == nil)
    }

    @Test func fittedRectKeepsAspectAndCenters() {
        let rect = SteamScreen.fittedRect(content: CGSize(width: 1000, height: 500), in: CGRect(x: 0, y: 0, width: 500, height: 500))
        #expect(rect == CGRect(x: 0, y: 125, width: 500, height: 250))
        #expect(SteamScreen.fittedRect(content: .zero, in: CGRect(x: 0, y: 0, width: 10, height: 10)) == .zero)
    }

    @Test func viewPointMapsToPagePixels() throws {
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 500)
        let page = CGSize(width: 1000, height: 500)
        // 화면은 y 125…375에 그려진다. 왼쪽 위 모서리
        let topLeftFlipped = try #require(SteamScreen.pagePoint(CGPoint(x: 0, y: 125), viewBounds: bounds, page: page, flipped: true))
        #expect(topLeftFlipped == CGPoint(x: 0, y: 0))
        // AppKit 좌표(아래가 0)에서 y 375가 화면 맨 위
        let topLeft = try #require(SteamScreen.pagePoint(CGPoint(x: 0, y: 375), viewBounds: bounds, page: page, flipped: false))
        #expect(topLeft == CGPoint(x: 0, y: 0))
        let middle = try #require(SteamScreen.pagePoint(CGPoint(x: 250, y: 250), viewBounds: bounds, page: page, flipped: false))
        #expect(middle == CGPoint(x: 500, y: 250))
        // 위아래 빈 곳은 화면 밖
        #expect(SteamScreen.pagePoint(CGPoint(x: 250, y: 50), viewBounds: bounds, page: page, flipped: false) == nil)
    }

    @Test func commandActsAsControl() {
        #expect(SteamScreen.modifiers(shift: false, control: false, option: false, command: true) == 2)
        #expect(SteamScreen.modifiers(shift: true, control: true, option: true, command: false) == 11)
        #expect(SteamScreen.modifiers(shift: false, control: false, option: false, command: false) == 0)
    }

    @Test func keyMapping() throws {
        let enter = try #require(SteamScreen.specialKey(macKeyCode: 36))
        #expect(enter.windowsCode == 13 && enter.text == "\r")
        #expect(SteamScreen.specialKey(macKeyCode: 51)?.key == "Backspace")
        #expect(SteamScreen.specialKey(macKeyCode: 123)?.windowsCode == 37)
        #expect(SteamScreen.specialKey(macKeyCode: 111)?.key == "F12")
        // 글자 키는 글자로 보낸다
        #expect(SteamScreen.specialKey(macKeyCode: 0) == nil)

        #expect(SteamScreen.shortcutKey(macKeyCode: 8) == SteamScreen.Key(key: "c", code: "KeyC", windowsCode: 67))
        #expect(SteamScreen.shortcutKey(macKeyCode: 9)?.windowsCode == 86)
        #expect(SteamScreen.shortcutKey(macKeyCode: 18) == SteamScreen.Key(key: "1", code: "Digit1", windowsCode: 49))
        #expect(SteamScreen.shortcutKey(macKeyCode: 123) == nil)
    }

    @Test func inputMethodCommandsBecomeKeys() throws {
        let enter = try #require(SteamScreen.key(forCommand: "insertNewline:"))
        #expect(enter.key.key == "Enter" && !enter.shift)
        let backtab = try #require(SteamScreen.key(forCommand: "insertBacktab:"))
        #expect(backtab.key.key == "Tab" && backtab.shift)
        #expect(SteamScreen.key(forCommand: "deleteBackward:")?.key.windowsCode == 8)
        #expect(SteamScreen.key(forCommand: "moveLeftAndModifySelection:")?.shift == true)
        #expect(SteamScreen.key(forCommand: "noop:") == nil)
    }

    @Test func steamURLProfilesAskRunningSteam() {
        let client = SteamClient(bottle: "steam", paths: Paths(home: URL(fileURLWithPath: "/tmp/x")), runner: FakeProcessRunner())
        let registered = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: ["-silent"])
        let library = client.openURLProfile("steam://open/games", among: [registered])
        #expect(library.exe == SteamClient.windowsExe && library.args == ["steam://open/games"] && library.id != registered.id)
        #expect(client.openMainProfile(among: [registered]).args == ["steam://open/main"])
    }
}

@Suite("Windows 화면: 메인 창 안에 겹친 페이지")
struct SteamChildPageTests {
    // 실제 Steam(2026-12-19): 메인 창 1280×800 @ (126,86), 상점 BrowserView 1278×657 @ (127,178)
    let main = (id: "main", rect: CGRect(x: 126, y: 86, width: 1280, height: 800))
    let login = (id: "login", rect: CGRect(x: 400, y: 270, width: 700, height: 440))

    @Test func 상점은_메인_창_안() {
        #expect(SteamScreen.parent(of: CGRect(x: 127, y: 178, width: 1278, height: 657), among: [main]) == "main")
    }

    @Test func 감싸는_창_중_가장_작은_것() {
        #expect(SteamScreen.parent(of: CGRect(x: 420, y: 300, width: 300, height: 200), among: [main, login]) == "login")
    }

    @Test func 밖에_있거나_같은_크기면_부모가_없다() {
        #expect(SteamScreen.parent(of: CGRect(x: 1300, y: 100, width: 400, height: 300), among: [main]) == nil)
        #expect(SteamScreen.parent(of: main.rect, among: [main]) == nil)
        #expect(SteamScreen.parent(of: .zero, among: [main]) == nil)
    }

    @Test func Steam이_만든_창과_웹_페이지() {
        #expect(SteamScreen.isPopupWindow(url: "about:blank?createflags=274&minwidth=1010&minheight=600&pid=0"))
        #expect(!SteamScreen.isPopupWindow(url: "https://store.steampowered.com/"))
    }

    @Test func 자리_읽기() {
        let data = Data(#"{"id":7,"result":{"result":{"type":"object","value":[127,178,1278,657]}}}"#.utf8)
        #expect(SteamScreen.screenRect(fromEvaluate: data) == CGRect(x: 127, y: 178, width: 1278, height: 657))
        #expect(SteamScreen.screenRect(fromEvaluate: Data(#"{"id":7,"result":{"result":{"type":"undefined"}}}"#.utf8)) == nil)
    }
}

@Suite("Steam 자체 업데이트 진행")
struct SteamUpdateLogTests {
    @Test func 한국어_다운로드_줄() throws {
        let text = "[2026-12-19 16:56:03] 업데이트 다운로드 중...(141,697/336,229KB)\r\n[2026-12-19 16:56:04] 업데이트 다운로드 중...(141,793/336,229KB)\r\n"
        let update = try #require(SteamClient.update(fromLog: text))
        #expect(update.message == "업데이트 다운로드 중...")
        #expect(abs(try #require(update.fraction) - 141_793.0 / 336_229.0) < 0.0001)
    }

    @Test func 영어_다운로드_줄과_진행률_없는_줄() throws {
        let english = try #require(SteamClient.update(fromLog: "[2026-12-19 16:56:04] Downloading update (1,024 of 2,048 KB)..."))
        #expect(english.message == "Downloading update ...")
        #expect(english.fraction == 0.5)
        let plain = try #require(SteamClient.update(fromLog: "[2026-12-19 16:58:00] Update complete, launching Steam...\n\n"))
        #expect(plain.message == "Update complete, launching Steam...")
        #expect(plain.fraction == nil)
        #expect(SteamClient.update(fromLog: "") == nil)
    }
}

@Suite("윈도우 Steam 설치")
struct SteamInstallerTests {
    @Test func runsCachedSetupSilentlyAndChecksSteamExe() throws {
        let home = try KosmicKrispTests.makeHome()
        let setup = home.paths.downloadsDir.appendingPathComponent(SteamInstaller.setupName)
        try FileManager.default.createDirectory(at: home.paths.downloadsDir, withIntermediateDirectories: true)
        try Data("MZ".utf8).write(to: setup)
        let steamExe = home.paths.prefixDir("jp").appendingPathComponent("drive_c/Program Files (x86)/Steam/steam.exe")
        let runner = FakeProcessRunner()
        runner.responder = { request in
            // 설치 프로그램이 steam.exe를 만든다
            if request.arguments.first == setup.path {
                try? FileManager.default.createDirectory(at: steamExe.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? Data("MZ".utf8).write(to: steamExe)
            }
            return nil
        }
        let installer = SteamInstaller(paths: home.paths, runner: runner)
        #expect(try installer.install(bottle: "jp"))
        #expect(runner.requests.count == 1)
        #expect(runner.requests[0].arguments == [setup.path, "/S"])
        #expect(runner.requests[0].environment?["WINEPREFIX"] == home.paths.prefixDir("jp").path)

        // 이미 있으면 다시 설치하지 않는다
        #expect(try installer.install(bottle: "jp") == false)
        #expect(runner.requests.count == 1)
    }

    @Test func failsWhenSteamExeDoesNotAppear() throws {
        let home = try KosmicKrispTests.makeHome()
        try FileManager.default.createDirectory(at: home.paths.downloadsDir, withIntermediateDirectories: true)
        try Data("MZ".utf8).write(to: home.paths.downloadsDir.appendingPathComponent(SteamInstaller.setupName))
        var installer = SteamInstaller(paths: home.paths, runner: FakeProcessRunner())
        installer.settleTime = 0
        #expect(throws: TequilaError.self) { try installer.install(bottle: "jp") }
    }
}

@Suite("Windows 화면: Steam의 맥 창 숨기기")
struct SteamClientProcessTests {
    @Test func picksSteamOwnProcessesOnly() {
        let ps = #"""
          501 /System/Library/CoreServices/Finder.app/Contents/MacOS/Finder
        37388 C:\Program Files (x86)\Steam\steam.exe -cef-disable-gpu -silent -cef-enable-debugging
        37405 C:\Program Files (x86)\Steam\bin\cef\cef.win64\steamwebhelper.exe -nocrashdialog -lang=ko_KR
        37420 C:\Program Files (x86)\Steam\bin\cef\cef.win64\steamwebhelper.exe --type=gpu-process --no-sandbox
        37426 C:\Program Files (x86)\Common Files\Steam\steamservice.exe /RunAsService
        30741 C:\windows\system32\explorer.exe /desktop
        40949 C:\Program Files (x86)\Steam\steamapps\common\Brotato\Brotato.exe
        40950 C:\Program Files (x86)\Steam\gameoverlayui64.exe -pid 40949
        41000 /Applications/Steam.app/Contents/MacOS/steam_osx
        """#
        #expect(SteamClient.clientProcessIDs(fromPS: ps) == [37388, 37405, 37420, 37426])
    }
}

@Suite("Windows 화면: Steam을 Dock 아이콘 없이")
struct SteamNoDockTests {
    @Test func onlyForViewerSteamWithInstalledLibrary() throws {
        let home = try TempHome()
        let steam = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe,
                                args: SteamClient.defaultArguments + [SteamViewer.argument])
        // 라이브러리가 아직 없으면 넣지 않는다
        #expect(SteamNoDock.environment(for: steam, paths: home.paths).isEmpty)

        let bundled = home.url.appendingPathComponent("bundle.dylib")
        try Data("v1".utf8).write(to: bundled)
        #expect(try SteamNoDock.install(from: bundled, paths: home.paths))
        let library = SteamNoDock.library(paths: home.paths)
        #expect(SteamNoDock.environment(for: steam, paths: home.paths) == [SteamNoDock.variable: library.path])

        // 창 보기 없이 켜는 Steam과 다른 게임은 그대로
        let plain = GameProfile(id: "steam", bottle: "steam", exe: SteamClient.windowsExe, args: SteamClient.defaultArguments)
        let game = GameProfile(id: "brotato", bottle: "steam", exe: #"C:\Program Files (x86)\Steam\steamapps\common\Brotato\Brotato.exe"#,
                               args: [SteamViewer.argument])
        #expect(SteamNoDock.environment(for: plain, paths: home.paths).isEmpty)
        #expect(SteamNoDock.environment(for: game, paths: home.paths).isEmpty)
    }

    @Test func installCopiesOnlyWhenChanged() throws {
        let home = try TempHome()
        let bundled = home.url.appendingPathComponent("bundle.dylib")
        try Data("v1".utf8).write(to: bundled)
        #expect(try SteamNoDock.install(from: bundled, paths: home.paths))
        #expect(try !SteamNoDock.install(from: bundled, paths: home.paths))
        try Data("v2".utf8).write(to: bundled)
        #expect(try SteamNoDock.install(from: bundled, paths: home.paths))
        #expect(try Data(contentsOf: SteamNoDock.library(paths: home.paths)) == Data("v2".utf8))
    }
}
