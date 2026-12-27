import Foundation
import Testing
@testable import TequilaKit

@Suite("클라이언트 창 (STOVE 등)")
struct ClientCaptureTests {
    @Test func installedClientIsFoundInDriveC() throws {
        let home = try TempHome()
        let stove = ClientApp.stove
        #expect(!stove.isInstalled(in: "stove", paths: home.paths))
        let exe = ClientCapture.hostPath(stove.exe, bottle: "stove", paths: home.paths)
        #expect(exe.path.hasSuffix("/drive_c/ProgramData/Smilegate/STOVE/STOVE.exe"))
        try FileManager.default.createDirectory(at: exe.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: exe)
        #expect(stove.isInstalled(in: "stove", paths: home.paths))
        #expect(stove.profile(bottle: "stove").exe == stove.exe)
        // 앞의 셋이 빠지면 STOVE의 가운데 페이지가 비어 보이고, 마지막이 빠지면 가끔 켜지다 종료된다
        #expect(stove.profile(bottle: "stove").args == ["--in-process-gpu", "--disable-gpu", "--disable-gpu-compositing", "--disable-stack-profiler"])
    }

    @Test func environmentNeedsTheLibrary() throws {
        let home = try TempHome()
        #expect(ClientCapture.environment(for: .stove, paths: home.paths).isEmpty)
        let library = SteamNoDock.library(paths: home.paths)
        try FileManager.default.createDirectory(at: library.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1]).write(to: library)
        let env = ClientCapture.environment(for: .stove, paths: home.paths)
        #expect(env["DYLD_INSERT_LIBRARIES"] == library.path)
        #expect(env["TEQUILA_NODOCK_MODE"] == "capture")
        #expect(env["TEQUILA_NODOCK_ONLY"] == #"\Smilegate\STOVE\;\Smilegate\watchdog\"#)
        #expect(env["TEQUILA_INPUT_DIR"] == ClientCapture.inputDirectory().path)
        // 소켓 경로는 유닉스 소켓 한도(104바이트) 안
        #expect(ClientCapture.socket(pid: 99999).path.utf8.count < 104)
    }

    @Test func onlyTheClientsOwnProcessesAreOwned() {
        #expect(ClientApp.owner(ofCommand: #"C:\ProgramData\Smilegate\STOVE\STOVE.exe "#) == .stove)
        #expect(ClientApp.owner(ofCommand: #"C:\ProgramData\Smilegate\STOVE\Etc\cef_x64\StoveCefHelper.exe --type=renderer"#) == .stove)
        // 게임은 인자에 클라이언트 경로가 있어도 클라이언트가 아니다
        #expect(ClientApp.owner(ofCommand: #"C:\Games\Foo\Foo.exe --launcher=C:\ProgramData\Smilegate\STOVE\STOVE.exe"#) == nil)
        #expect(ClientApp.owner(ofCommand: "/System/Library/CoreServices/WallpaperAgent.app/Contents/MacOS/WallpaperAgent") == nil)
        #expect(ClientApp.owner(ofCommand: "") == nil)
    }

    @Test func staleSocketsAreRemoved() throws {
        let home = try TempHome()
        let mine = home.url.appendingPathComponent("\(getpid()).sock"), dead = home.url.appendingPathComponent("99999999.sock")
        try Data().write(to: mine)
        try Data().write(to: dead)
        ClientCapture.removeStaleSockets(in: home.url)
        #expect(FileOps.exists(mine))
        #expect(!FileOps.exists(dead))
    }

    @Test func commandsAreSingleLines() {
        #expect(ClientCapture.mouse(window: 12, .down, x: 10, y: 20.5, button: 0, clicks: 1, flags: 0) == "mouse 12 down 10 20.5 0 1 0")
        #expect(ClientCapture.scroll(window: 3, x: 1, y: 2, dx: 0, dy: -40) == "scroll 3 1 2 0 -40")
        #expect(ClientCapture.key(window: 3, down: false, keyCode: 51, flags: 131072) == "key 3 up 51 131072")
        #expect(ClientCapture.text(window: 3, "안녕 하세요") == "text 3 안녕 하세요")
        #expect(ClientCapture.text(window: 3, "\n") == nil)
        #expect(ClientCapture.move(window: 3, x: 0, y: 24) == "move 3 0 24")
        #expect(ClientCapture.close(window: 3) == "close 3")
        #expect(ClientCapture.minimize(window: 3) == "minimize 3")
        #expect(ClientCapture.restore(window: 3) == "restore 3")
        #expect(ClientCapture.minimizedLevel != ClientCapture.windowLevel)
    }

    @Test("안내 창과 뒤를 어둡게 하는 막은 본 창에 딸린 창으로 본다")
    func primaryWindows() {
        // STOVE 게임 설치에서 실제로 뜬 창들 (뒤에서 앞)
        let main = ClientWindowGroups.Window(id: 1, pid: 9, frame: CGRect(x: 50, y: 8, width: 1288, height: 802))
        let dim = ClientWindowGroups.Window(id: 2, pid: 9, frame: CGRect(x: 4, y: 3, width: 1280, height: 797))
        let dialog = ClientWindowGroups.Window(id: 3, pid: 9, frame: CGRect(x: 405, y: 176, width: 564, height: 426))
        #expect(ClientWindowGroups.primaries([main, dim, dialog], known: []) == [1])
        // 순서가 바뀌어도 한 번 정한 본 창은 그대로
        #expect(ClientWindowGroups.primaries([dialog, main, dim], known: [1]) == [1])
        // 다른 프로그램의 창, 옆에 따로 뜬 창은 본 창
        let other = ClientWindowGroups.Window(id: 4, pid: 7, frame: dialog.frame)
        let aside = ClientWindowGroups.Window(id: 5, pid: 9, frame: CGRect(x: 1400, y: 0, width: 400, height: 600))
        #expect(ClientWindowGroups.primaries([main, other, aside], known: [1]) == [1, 4, 5])
        // 로그인 창 다음에 더 큰 본 창이 뜨고, 본 창이 닫히면 남은 창이 본 창
        let login = ClientWindowGroups.Window(id: 6, pid: 9, frame: CGRect(x: 190, y: 0, width: 580, height: 660))
        #expect(ClientWindowGroups.primaries([login, main], known: [6]) == [1, 6])
        #expect(ClientWindowGroups.primaries([dialog], known: [1]) == [3])
    }

    @Test func newWindowsAreBroughtInside() {
        let bounds = CGSize(width: 1288, height: 802)
        // STOVE가 뜨는 자리: 오른쪽 아래로 넘친다
        #expect(ClientPlacement.target(frame: CGRect(x: 313, y: 114, width: 1288, height: 802), bounds: bounds) == .zero)
        #expect(ClientPlacement.target(frame: CGRect(x: 900, y: 100, width: 580, height: 660), bounds: bounds) == CGPoint(x: 354, y: 71))
        // 안에 있거나, 더 커서 넘쳐도 이미 맞춘 자리면 그대로
        #expect(ClientPlacement.target(frame: CGRect(x: 100, y: 50, width: 580, height: 660), bounds: bounds) == nil)
        #expect(ClientPlacement.target(frame: CGRect(x: 0, y: 0, width: 1400, height: 900), bounds: bounds) == nil)
    }
}
