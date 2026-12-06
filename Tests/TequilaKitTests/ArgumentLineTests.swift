import Foundation
import Testing
@testable import TequilaKit

@Suite("ArgumentLine·TerminalScript")
struct ArgumentLineTests {
    @Test func splitPlainAndQuoted() throws {
        #expect(try ArgumentLine.split("-windowed  -w 1280") == ["-windowed", "-w", "1280"])
        #expect(try ArgumentLine.split(#"-name="두 단어" 'a b' c\ d"#) == ["-name=두 단어", "a b", "c d"])
        #expect(try ArgumentLine.split(#""" x"#) == ["", "x"])
        #expect(try ArgumentLine.split("   ") == [])
        #expect(try ArgumentLine.split(#""a \"q\" b""#) == [#"a "q" b"#])
    }

    @Test func unclosedQuoteThrows() {
        #expect(throws: TequilaError.self) { try ArgumentLine.split(#"-a "open"#) }
    }

    @Test(arguments: [
        ["-windowed"], ["a b", "-x"], [""], [#"say "hi""#], [#"C:\Games\x.ini"#], ["it's"], [],
    ] as [[String]])
    func joinRoundTrips(_ args: [String]) throws {
        #expect(try ArgumentLine.split(ArgumentLine.join(args)) == args)
    }

    @Test func joinQuotesOnlyWhenNeeded() {
        #expect(ArgumentLine.join(["-a", "b c"]) == #"-a "b c""#)
        #expect(ShellQuote.quote("it's") == #"'it'\''s'"#)
    }

    @Test func terminalScriptExportsBottleEnvironment() throws {
        let home = try WineLauncherTests.makeHome(config: BottleConfig(name: "jp", locale: "ja_JP.UTF-8", env: ["GAME_OPT": "a 'b'"]))
        let manager = BottleManager(paths: home.paths, runner: FakeProcessRunner())
        let script = try manager.terminalScript(bottle: "jp", command: .cmd)
        let prefix = home.paths.prefixDir("jp").path
        #expect(script.contains("export WINEPREFIX='\(prefix)'\n"))
        #expect(script.contains("export LC_ALL='ja_JP.UTF-8'\n"))
        #expect(script.contains(#"export GAME_OPT='a '\''b'\'''"#))
        #expect(script.contains("cd '\(prefix)/drive_c' || exit 1\n"))
        #expect(script.hasSuffix("exec wine cmd\n"))
        #expect(try manager.terminalScript(bottle: "jp", command: .shell).contains(#"exec "${SHELL:-/bin/zsh}" -i"#))

        // zsh로 문법 확인
        let file = home.url.appendingPathComponent("t.command")
        try Data(script.utf8).write(to: file)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-n", file.path]
        try p.run()
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
    }
}
