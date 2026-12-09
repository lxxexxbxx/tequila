import Foundation

/// 앱 번들 안의 `tequila` CLI를 `~/.local/bin/tequila`로 연결하고, 필요하면 `~/.zprofile`에 PATH 한 줄을 넣는다.
///
/// 앱(GUI)만 받은 사용자가 터미널에서도 쓰게 한다. 앱을 옮기면 링크가 깨지므로 앱을 다시 열어 같은 버튼을 누르면 된다.
public struct CLIInstaller: Sendable {
    /// 앱 번들 안 CLI의 상대 경로 (scripts/build-app.sh가 넣는다)
    public static let embeddedPath = "Contents/Resources/bin/tequila"
    public static let pathLine = #"export PATH="$HOME/.local/bin:$PATH"  # tequila"#

    public let home: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    public var binDir: URL { home.appendingPathComponent(".local/bin", isDirectory: true) }
    public var link: URL { binDir.appendingPathComponent("tequila") }
    public var zprofile: URL { home.appendingPathComponent(".zprofile") }

    public static func embedded(in bundle: URL) -> URL? {
        let url = bundle.appendingPathComponent(embeddedPath)
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    public enum Status: Equatable, Sendable {
        /// 링크가 이 앱의 CLI를 가리키고 PATH에도 있다
        case installed
        /// 링크는 맞는데 zsh 시작 파일에 PATH가 없다
        case notOnPath
        /// 링크가 없거나 다른 파일(직접 빌드한 CLI 등)이다
        case notInstalled
    }

    public func status(embedded: URL) -> Status {
        let target = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)
        guard target.map({ URL(fileURLWithPath: $0).standardizedFileURL == embedded.standardizedFileURL }) == true else {
            return .notInstalled
        }
        return hasPathLine() ? .installed : .notOnPath
    }

    /// zsh 시작 파일 중 하나가 ~/.local/bin을 PATH에 넣는가
    public func hasPathLine() -> Bool {
        [".zprofile", ".zshrc", ".zshenv"].contains { name in
            guard let text = try? String(contentsOf: home.appendingPathComponent(name), encoding: .utf8) else { return false }
            return text.split(separator: "\n").contains { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return !trimmed.hasPrefix("#") && trimmed.contains("PATH") && trimmed.contains(".local/bin")
            }
        }
    }

    /// 링크를 만들고(있던 파일은 휴지통으로), PATH 줄이 없으면 ~/.zprofile 끝에 붙인다. PATH 줄을 넣었으면 true
    @discardableResult
    public func install(embedded: URL) throws -> Bool {
        let fm = FileManager.default
        try fm.createDirectory(at: binDir, withIntermediateDirectories: true)
        if (try? fm.attributesOfItem(atPath: link.path)) != nil {
            if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != nil {
                try fm.removeItem(at: link)
            } else {
                _ = try FileOps.trash(link)
            }
        }
        try fm.createSymbolicLink(at: link, withDestinationURL: embedded)
        guard !hasPathLine() else { return false }
        var text = (try? String(contentsOf: zprofile, encoding: .utf8)) ?? ""
        if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
        text += Self.pathLine + "\n"
        try text.write(to: zprofile, atomically: true, encoding: .utf8)
        return true
    }
}

/// 처음 실행 안내가 필요한가 (GUI가 창을 열 때 본다)
public enum FirstRun {
    public struct State: Equatable, Sendable {
        public var rosetta: Bool
        public var runtime: Bool
        public var bottle: Bool
        public var isComplete: Bool { rosetta && runtime && bottle }

        public init(rosetta: Bool, runtime: Bool, bottle: Bool) {
            self.rosetta = rosetta
            self.runtime = runtime
            self.bottle = bottle
        }
    }

    public static func state(paths: Paths, runner: any ProcessRunner) -> State {
        State(
            rosetta: Doctor(paths: paths, runner: runner).checkRosetta().status == .ok,
            runtime: !RuntimeStore(paths: paths).installed().isEmpty,
            bottle: !BottleStore(paths: paths).all().isEmpty
        )
    }

    /// 새 보틀의 렌더러: KosmicKrisp가 도는 macOS면 DXVK(Unity·Unreal 등 DX11), 아니면 wined3d
    public static func suggestedRenderer(macOSVersion: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> Renderer {
        macOSVersion.majorVersion >= RendererManager.kosmicKrispMinimumMacOS ? .dxvk : .wined3d
    }

    /// 관리자 암호 창을 띄워 Rosetta 2를 설치하는 AppleScript (사용자가 암호를 넣는다)
    public static let rosettaInstallScript =
        #"do shell script "/usr/sbin/softwareupdate --install-rosetta --agree-to-license" with administrator privileges"#
}
