import Foundation
import Testing
@testable import TequilaKit

@Suite("Paths")
struct PathsTests {
    @Test func usesBottleHomeEnvironment() {
        let paths = Paths.resolve(environment: ["TEQUILA_HOME": "/tmp/x y/bottle"])
        #expect(paths.home.path == "/tmp/x y/bottle")
        #expect(paths.prefixDir("jp").path == "/tmp/x y/bottle/bottles/jp/prefix")
        #expect(paths.runtimeInfoFile("staging-11.23").path == "/tmp/x y/bottle/runtimes/staging-11.23/runtime.json")
    }

    @Test func relativeBottleHomeIsResolvedAgainstCurrentDirectory() {
        let paths = Paths.resolve(environment: ["TEQUILA_HOME": "data"], currentDirectory: "/work")
        #expect(paths.home.path == "/work/data")
    }

    @Test func defaultsToApplicationSupport() {
        let paths = Paths.resolve(environment: [:])
        #expect(paths.home.path.hasSuffix("Library/Application Support/tequila"))
    }
}

@Suite("Identifier")
struct IdentifierTests {
    @Test(arguments: ["jp", "a", "test-1", "sample_rpg", "0abc", "a234567890123456789012345678901b"])
    func accepts(_ name: String) {
        #expect(Identifier.isValid(name))
    }

    @Test(arguments: ["", "JP", "-jp", "_jp", "..", "a/b", "../etc", "jp game", "日本", "a2345678901234567890123456789012x", "jp.1"])
    func rejects(_ name: String) {
        #expect(!Identifier.isValid(name))
    }

    @Test func validateThrowsUserError() {
        #expect(throws: TequilaError.self) { try Identifier.validate("../x", kind: "보틀") }
        do {
            try Identifier.validate("Bad", kind: "보틀")
        } catch let e as TequilaError {
            #expect(e.exitCode == 1)
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }
}

@Suite("EnvironmentKey")
struct EnvironmentKeyTests {
    @Test func parsesAssignmentWithEqualsInValue() throws {
        let (k, v) = try EnvironmentKey.parseAssignment("WINEDLLOVERRIDES=d3d11=n,b")
        #expect(k == "WINEDLLOVERRIDES")
        #expect(v == "d3d11=n,b")
    }

    @Test func allowsEmptyValue() throws {
        let (k, v) = try EnvironmentKey.parseAssignment("FOO=")
        #expect(k == "FOO" && v == "")
    }

    @Test(arguments: ["FOO", "=x", "1A=b", "A-B=c"])
    func rejectsBadAssignments(_ text: String) {
        #expect(throws: TequilaError.self) { try EnvironmentKey.parseAssignment(text) }
    }
}

@Suite("VersionOrder")
struct VersionOrderTests {
    @Test func comparesNumerically() {
        #expect(VersionOrder.compare("11.18", "11.9") > 0)
        #expect(VersionOrder.compare("11.6_1", "11.6") > 0)
        #expect(VersionOrder.compare("11.0_1", "11.23") < 0)
        #expect(VersionOrder.compare("11.23", "11.23") == 0)
    }
}

@Suite("LiveProcessRunner")
struct LiveProcessRunnerTests {
    @Test func capturesOutputAndExitCode() throws {
        let home = try TempHome()
        let runner = LiveProcessRunner(scratchDirectory: home.paths.tmpDir)
        let result = try runner.run(ProcessRequest(executable: "/bin/sh", arguments: ["-c", "echo out; echo err >&2; exit 3"]))
        #expect(result.exitCode == 3)
        #expect(result.stdout == "out\n")
        #expect(result.stderr == "err\n")
    }

    @Test func passesEnvironmentAndWorkingDirectoryWithSpaces() throws {
        let home = try TempHome()
        let dir = home.url.appendingPathComponent("with space", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let runner = LiveProcessRunner(scratchDirectory: home.paths.tmpDir)
        let result = try runner.run(ProcessRequest(
            executable: "/bin/sh", arguments: ["-c", "pwd; echo \"$FOO\""],
            environment: ["FOO": "a b", "PATH": "/usr/bin:/bin"], currentDirectory: dir.path
        ))
        let lines = result.stdout.split(separator: "\n").map(String.init)
        #expect(lines.first?.hasSuffix("/with space") == true)
        #expect(lines.last == "a b")
    }

    @Test func appendsToFileOutput() throws {
        let home = try TempHome()
        let log = home.url.appendingPathComponent("out.log")
        try Data("header\n".utf8).write(to: log)
        let runner = LiveProcessRunner(scratchDirectory: home.paths.tmpDir)
        let handle = try runner.start(ProcessRequest(executable: "/bin/echo", arguments: ["hello"], output: .file(log)))
        #expect(handle.wait() == 0)
        #expect(try String(contentsOf: log, encoding: .utf8) == "header\nhello\n")
    }

    @Test func reportsSignalAs128PlusSignal() throws {
        let home = try TempHome()
        let runner = LiveProcessRunner(scratchDirectory: home.paths.tmpDir)
        let result = try runner.run(ProcessRequest(executable: "/bin/sh", arguments: ["-c", "kill -TERM $$"]))
        #expect(result.exitCode == 128 + SIGTERM)
    }
}
