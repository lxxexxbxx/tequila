import Foundation

/// 보틀에서 지금 돌고 있는 게임. 앱이 켠 것만이 아니라 Steam이나 STOVE에서 켠 것도 본다
public struct BottleActivity: Sendable {
    let paths: Paths
    let runner: any ProcessRunner

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    /// 끄기 전에 켜져 있던 것. 일이 끝난 뒤 다시 켜는 데 쓴다
    public struct Stopped: Equatable, Sendable {
        public var steam = false
        public var clients: [ClientApp] = []

        public init(steam: Bool = false, clients: [ClientApp] = []) {
            self.steam = steam
            self.clients = clients
        }
    }

    /// 돌고 있는 게임의 실행 파일 이름. Windows 자체, Steam, 클라이언트, WebView2, 충돌 보고 도구는 세지 않는다
    public func games(in bottle: String) throws -> [String] {
        var names: [String] = []
        for exe in try found(in: bottle, Self.gameExe) {
            let name = exe.split(separator: "\\").last.map(String.init) ?? exe
            if !names.contains(name) { names.append(name) }
        }
        return names
    }

    /// 켜져 있는 클라이언트 (STOVE 등)
    func clients(in bottle: String) throws -> [ClientApp] {
        let running = try found(in: bottle, ClientApp.owner(ofCommand:))
        return ClientApp.known.filter(running.contains)
    }

    /// 이 보틀의 프로세스 중 pick이 고른 것
    private func found<T>(in bottle: String, _ pick: (String) -> T?) throws -> [T] {
        let result = try runner.run(ProcessRequest(executable: "/bin/ps", arguments: ["-axo", "pid=,command="]))
        guard result.succeeded else { throw TequilaError.environment("돌고 있는 프로그램을 확인하지 못했습니다 (ps 종료 코드 \(result.exitCode))") }
        return result.stdout.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let value = pick(String(parts[1])), belongs(String(parts[0]), to: bottle) else { return nil }
            return value
        }
    }

    /// 명령 줄(`C:\...\x.exe 인자…`)이 게임이면 그 exe 경로
    static func gameExe(ofCommand command: String) -> String? {
        guard ExecutableTarget.isWindowsPath(command), let end = command.range(of: ".exe", options: .caseInsensitive),
              ClientApp.owner(ofCommand: command) == nil else { return nil }
        let exe = String(command[..<end.upperBound]), lower = exe.lowercased()
        if lower.dropFirst(2).hasPrefix(#"\windows\"#) || lower.contains(#"\microsoft\"#) { return nil }
        // Steam 자신만 뺀다. steamcmd로 받은 게임도 ~/games/steam 아래에 있어 폴더 이름만으로는 모른다
        let folder = lower.dropFirst(2)
        let steamFolders = [#"\program files (x86)\steam\"#, #"\program files\steam\"#, #"\program files (x86)\common files\steam\"#, #"\program files\common files\steam\"#]
        if steamFolders.contains(where: folder.hasPrefix), !lower.contains(#"\steamapps\"#) { return nil }
        let name = lower.split(separator: "\\").last ?? ""
        return ["crashreport", "crashpad", "crashhandler"].contains { name.contains($0) } ? nil : exe
    }

    /// Wine 프로세스는 자기 보틀의 파일을 열어 둔다. 알아낼 수 없으면 이 보틀의 것일 수 있다고 본다
    private func belongs(_ pid: String, to bottle: String) -> Bool {
        let files = (try? runner.run(ProcessRequest(executable: "/usr/sbin/lsof", arguments: ["-Fn", "-p", pid])))?.stdout ?? ""
        return files.contains(paths.prefixDir(bottle).path + "/") || !files.contains(paths.bottlesDir.path + "/")
    }

    /// 보틀의 프로그램을 모두 끈다. Steam에는 먼저 정상 종료를 부탁한다
    @discardableResult
    public func stop(_ bottle: String) throws -> Stopped {
        let steam = SteamClient(bottle: bottle, paths: paths, runner: runner)
        let stopped = Stopped(steam: steam.isInstalled && steam.isRunning(), clients: try clients(in: bottle))
        if stopped.steam {
            let games = (try? GameStore(paths: paths).all()) ?? []
            _ = try GameLaunch.start(steam.shutdownProfile(among: games), paths: paths, runner: runner, options: .init(detach: true))
            _ = steam.waitUntilStopped(timeout: 60)
        }
        let manager = BottleManager(paths: paths, runner: runner)
        let config = try manager.store.load(bottle)
        _ = try manager.killServer(config)
        guard try manager.waitForServer(config, timeout: 30) else {
            throw TequilaError.environment("보틀 \(bottle)의 프로그램이 30초 안에 꺼지지 않았습니다. 잠시 뒤 다시 해 보세요")
        }
        return stopped
    }
}
