import Foundation
import Testing
@testable import TequilaKit

@Suite("명령줄 도구 설치와 처음 설정")
struct FirstRunTests {
    static func tempHome() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tequila-cli-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func fakeCLI(in dir: URL) throws -> URL {
        let cli = dir.appendingPathComponent("Tequila.app/\(CLIInstaller.embeddedPath)")
        try FileManager.default.createDirectory(at: cli.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: cli)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cli.path)
        return cli
    }

    @Test("링크를 만들고 ~/.zprofile에 PATH를 한 번만 넣는다")
    func installsLinkAndPathOnce() throws {
        let home = try Self.tempHome()
        defer { try? FileManager.default.removeItem(at: home) }
        try Data("export FOO=1".utf8).write(to: home.appendingPathComponent(".zprofile"))
        let cli = try Self.fakeCLI(in: home)
        let installer = CLIInstaller(home: home)
        #expect(installer.status(embedded: cli) == .notInstalled)

        #expect(try installer.install(embedded: cli) == true)
        #expect(installer.status(embedded: cli) == .installed)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: installer.link.path) == cli.path)
        let profile = try String(contentsOf: installer.zprofile, encoding: .utf8)
        #expect(profile == "export FOO=1\n\(CLIInstaller.pathLine)\n")

        // 다시 눌러도 줄이 늘지 않는다
        #expect(try installer.install(embedded: cli) == false)
        #expect(try String(contentsOf: installer.zprofile, encoding: .utf8) == profile)
    }

    @Test("이미 .zshrc가 PATH를 넣으면 .zprofile은 건드리지 않고, 주석은 무시한다")
    func respectsExistingPath() throws {
        let home = try Self.tempHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let cli = try Self.fakeCLI(in: home)
        let installer = CLIInstaller(home: home)
        try Data("# export PATH=\"$HOME/.local/bin:$PATH\"\n".utf8).write(to: home.appendingPathComponent(".zshrc"))
        #expect(!installer.hasPathLine())
        try Data("export PATH=\"$HOME/.local/bin:$PATH\"\n".utf8).write(to: home.appendingPathComponent(".zshrc"))
        #expect(installer.hasPathLine())
        #expect(try installer.install(embedded: cli) == false)
        #expect(!FileManager.default.fileExists(atPath: installer.zprofile.path))
    }

    @Test("새 보틀의 렌더러는 macOS 26 이상이면 DXVK")
    func suggestedRenderer() {
        #expect(FirstRun.suggestedRenderer(macOSVersion: OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)) == .dxvk)
        #expect(FirstRun.suggestedRenderer(macOSVersion: OperatingSystemVersion(majorVersion: 15, minorVersion: 5, patchVersion: 0)) == .wined3d)
    }
}
