import Foundation

/// Wine 크래시 대화상자(winedbg의 “프로그램 오류”) 켜고 끄기.
///
/// 런처가 띄운 하위 프로세스(Steam의 steamwebhelper 등)가 죽을 때마다 대화상자가 쌓인다.
/// `HKCU\Software\Wine\WineDbg\ShowCrashDialog`=0이면 대화상자 없이 끝난다 (실행 로그에는 그대로 남는다)
public struct CrashDialogSetting: Sendable {
    public static let key = #"HKCU\Software\Wine\WineDbg"#
    public static let value = "ShowCrashDialog"

    let paths: Paths
    let runner: any ProcessRunner

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    /// 대화상자를 보여 주는가. 값이 없으면 Wine 기본값(보여 줌)
    public func isShown(bottle: String) -> Bool {
        let userReg = paths.prefixDir(bottle).appendingPathComponent("user.reg")
        guard let text = try? String(contentsOf: userReg, encoding: .utf8) else { return true }
        return Self.parseShown(userReg: text)
    }

    /// user.reg에서 `[Software\\Wine\\WineDbg]`의 `"ShowCrashDialog"=dword:0`을 찾는다
    static func parseShown(userReg text: String) -> Bool {
        let section = WineRegistryFile(parsing: text).section(named: #"Software\\Wine\\WineDbg"#)
        guard let section else { return true }
        for line in section.text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\"\(value)\"=dword:") else { continue }
            return UInt32(trimmed.split(separator: ":").last ?? "", radix: 16) != 0
        }
        return true
    }

    public func set(bottle name: String, shown: Bool) throws {
        let manager = BottleManager(paths: paths, runner: runner)
        let resolved = try manager.resolve(try manager.store.load(name))
        let env = resolved.environment.variables
        let result = try runner.run(ProcessRequest(
            executable: resolved.wine.path,
            arguments: ["reg", "add", Self.key, "/v", Self.value, "/t", "REG_DWORD", "/d", shown ? "1" : "0", "/f"],
            environment: env
        ))
        _ = try runner.run(ProcessRequest(executable: resolved.wineserver.path, arguments: ["-w"], environment: env))
        guard result.succeeded else {
            throw TequilaError.environment("레지스트리 쓰기 실패 (reg 종료 코드 \(result.exitCode)): \(result.stderr.suffix(400))")
        }
    }
}

/// Microsoft Edge WebView2 런타임 (STOVE 등 웹 화면을 쓰는 런처가 요구한다).
///
/// 런처들은 보통 `powershell Start-Process`로 설치 프로그램을 부르는데, Wine의 powershell은 빈 껍데기라
/// 아무 일도 일어나지 않고 런처가 조용히 꺼진다. 설치 프로그램(부트스트래퍼)을 직접 돌리면 설치된다 (docs/NOTES.md STOVE 절)
public struct WebView2Installer: Sendable {
    /// Microsoft의 상시(Evergreen) 부트스트래퍼 주소
    public static let bootstrapperURL = URL(string: "https://go.microsoft.com/fwlink/p/?LinkId=2124703")!
    public static let bootstrapperName = "MicrosoftEdgeWebview2Setup.exe"

    let paths: Paths
    let runner: any ProcessRunner

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    /// 설치된 WebView2 버전 (없으면 nil)
    public func installedVersion(bottle: String) -> String? {
        Self.installedVersion(prefix: paths.prefixDir(bottle))
    }

    static func installedVersion(prefix: URL) -> String? {
        let app = prefix.appendingPathComponent("drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application", isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: app.path) else { return nil }
        return entries
            .filter { $0.first?.isNumber == true && FileOps.exists(app.appendingPathComponent("\($0)/msedgewebview2.exe")) }
            .max { VersionOrder.compare($0, $1) < 0 }
    }

    /// 부트스트래퍼(약 2MB)를 캐시에 받아 두고 보틀에서 조용히 설치한다. 설치는 인터넷에서 런타임을 더 받는다 (수백 MB)
    @discardableResult
    public func install(
        bottle name: String,
        progress: @escaping @Sendable (_ received: Int64, _ total: Int64) -> Void = { _, _ in }
    ) throws -> String {
        let setup = paths.downloadsDir.appendingPathComponent(Self.bootstrapperName)
        if (FileOps.fileSize(setup) ?? 0) == 0 {
            try Downloader.download(from: Self.bootstrapperURL, to: setup, progress: progress)
        }
        let manager = BottleManager(paths: paths, runner: runner)
        let resolved = try manager.resolve(try manager.store.load(name))
        let env = resolved.environment.variables
        let result = try runner.run(ProcessRequest(
            executable: resolved.wine.path, arguments: [setup.path, "/silent", "/install"], environment: env,
            currentDirectory: paths.downloadsDir.path
        ))
        _ = try runner.run(ProcessRequest(executable: resolved.wineserver.path, arguments: ["-w"], environment: env))
        guard let version = installedVersion(bottle: name) else {
            throw TequilaError.environment("WebView2가 설치되지 않았습니다 (설치 프로그램 종료 코드 \(result.exitCode)). 인터넷 연결을 확인하고 다시 해 보세요")
        }
        return version
    }
}
