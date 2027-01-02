import Foundation

/// 보틀에 윈도우용 Steam 클라이언트를 설치함 (Valve 공식 설치 프로그램 SteamSetup.exe를 조용히 실행).
///
/// 설치 프로그램(약 2 MB)은 캐시에 받아 두고 다시 씀. Steam 본체는 처음 켤 때 Steam이 스스로 받음 (수백 MB)
public struct SteamInstaller: Sendable {
    public static let setupURL = URL(string: "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe")!
    public static let setupName = "SteamSetup.exe"

    let paths: Paths
    let runner: any ProcessRunner
    /// 설치 프로그램이 끝난 뒤 steam.exe가 보이기를 기다리는 시간
    var settleTime: TimeInterval = 10

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    /// 설치 프로그램 실행 인자. NSIS 설치 프로그램이라 `/S`면 묻지 않고 기본 위치(C:\Program Files (x86)\Steam)에 설치함
    static let setupArguments = ["/S"]

    /// 설치하고 steam.exe가 생겼는지 확인함. 이미 있으면 아무것도 하지 않음. 새로 설치했으면 true
    @discardableResult
    public func install(
        bottle name: String,
        log: @escaping @Sendable (String) -> Void = { _ in },
        progress: @escaping @Sendable (_ received: Int64, _ total: Int64) -> Void = { _, _ in }
    ) throws -> Bool {
        let client = SteamClient(bottle: name, paths: paths, runner: runner)
        if client.isInstalled {
            log(L("Steam이 이미 설치돼 있습니다"))
            return false
        }
        let setup = paths.downloadsDir.appendingPathComponent(Self.setupName)
        if (FileOps.fileSize(setup) ?? 0) == 0 {
            log(L("SteamSetup.exe 받는 중 (\(Self.setupURL.host ?? ""))"))
            try Downloader.download(from: Self.setupURL, to: setup, progress: progress)
        }
        let manager = BottleManager(paths: paths, runner: runner)
        let resolved = try manager.resolve(try manager.store.load(name))
        log(L("Steam 설치 프로그램 실행"))
        let result = try runner.run(ProcessRequest(
            executable: resolved.wine.path, arguments: [setup.path] + Self.setupArguments,
            environment: resolved.environment.variables, currentDirectory: paths.downloadsDir.path
        ))
        // 설치 프로그램이 끝나도 파일이 늦게 보일 수 있어 잠깐 기다림
        let deadline = Date().addingTimeInterval(settleTime)
        while !client.isInstalled, Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        guard client.isInstalled else {
            throw TequilaError.environment(L("Steam이 설치되지 않았습니다 (설치 프로그램 종료 코드 \(result.exitCode)). 인터넷 연결을 확인하고 다시 해 보세요"))
        }
        log(L("Steam 설치 완료"))
        return true
    }
}
