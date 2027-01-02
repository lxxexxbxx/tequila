import Darwin
import Foundation

public enum CheckStatus: String, Sendable {
    case ok = "OK"
    case warn = "WARN"
    case fail = "FAIL"
}

public struct DoctorCheck: Sendable, Equatable {
    public var title: String
    public var status: CheckStatus
    public var detail: String
    /// 해결 방법. 문제가 없으면 nil.
    public var fix: String?

    public init(title: String, status: CheckStatus, detail: String, fix: String? = nil) {
        self.title = title
        self.status = status
        self.detail = detail
        self.fix = fix
    }
}

/// 실행 환경 점검 (`tequila doctor`).
public struct Doctor: Sendable {
    public static let lowDiskThreshold: Int64 = 10 * 1024 * 1024 * 1024

    let paths: Paths
    let runner: any ProcessRunner
    let environment: [String: String]

    public init(paths: Paths, runner: any ProcessRunner, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.paths = paths
        self.runner = runner
        self.environment = environment
    }

    public func run() -> [DoctorCheck] {
        var checks: [DoctorCheck] = []
        checks.append(checkArchitecture())
        checks.append(checkRosetta())
        checks.append(checkMacOSVersion())
        checks.append(contentsOf: checkRuntime())
        checks.append(checkGUISession())
        checks.append(checkDiskSpace())
        checks.append(checkBottles())
        return checks
    }

    // MARK: - 개별 점검

    public static func machineArchitecture() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }

    func checkArchitecture() -> DoctorCheck {
        let arch = Self.machineArchitecture()
        if arch == "arm64" {
            return DoctorCheck(title: L("CPU 아키텍처"), status: .ok, detail: L("arm64 (Apple Silicon): Wine(x86_64)은 Rosetta 2로 실행"))
        }
        return DoctorCheck(title: L("CPU 아키텍처"), status: .ok, detail: L("\(arch): Rosetta 없이 실행"))
    }

    public func checkRosetta() -> DoctorCheck {
        guard Self.machineArchitecture() == "arm64" else {
            return DoctorCheck(title: "Rosetta 2", status: .ok, detail: L("Intel Mac이라 필요 없음"))
        }
        let result = try? runner.run(ProcessRequest(executable: "/usr/bin/arch", arguments: ["-x86_64", "/usr/bin/true"]))
        if result?.succeeded == true {
            return DoctorCheck(title: "Rosetta 2", status: .ok, detail: L("설치됨"))
        }
        return DoctorCheck(
            title: "Rosetta 2", status: .fail, detail: L("설치되지 않음, Wine 바이너리(x86_64)를 실행할 수 없음"),
            fix: L("터미널에서 직접 실행: softwareupdate --install-rosetta --agree-to-license")
        )
    }

    func checkMacOSVersion() -> DoctorCheck {
        let version = (try? runner.run(ProcessRequest(executable: "/usr/bin/sw_vers", arguments: ["-productVersion"])))?.trimmedOutput ?? ""
        let build = (try? runner.run(ProcessRequest(executable: "/usr/bin/sw_vers", arguments: ["-buildVersion"])))?.trimmedOutput ?? ""
        guard !version.isEmpty else {
            return DoctorCheck(title: L("macOS 버전"), status: .warn, detail: L("sw_vers로 확인하지 못함"))
        }
        let detail = build.isEmpty ? version : "\(version) (\(build))"
        if VersionOrder.compare(version, "10.15") < 0 {
            return DoctorCheck(title: L("macOS 버전"), status: .fail, detail: L("\(detail): Gcenx Wine 빌드는 Catalina(10.15) 이상 필요"))
        }
        if VersionOrder.compare(version, String(RendererManager.kosmicKrispMinimumMacOS)) < 0 {
            return DoctorCheck(
                title: L("macOS 버전"), status: .warn,
                detail: L("\(detail): KosmicKrisp(DXVK 2.x 이후, Mesa)는 macOS \(RendererManager.kosmicKrispMinimumMacOS) 이상에서만 돕니다. DXVK는 1.10 계열(MoltenVK)만 쓸 수 있습니다"),
                fix: L("macOS \(RendererManager.kosmicKrispMinimumMacOS) 이상으로 업데이트")
            )
        }
        return DoctorCheck(title: L("macOS 버전"), status: .ok, detail: detail)
    }

    func checkRuntime() -> [DoctorCheck] {
        let store = RuntimeStore(paths: paths)
        let installed = store.installed()
        guard let defaultID = store.defaultRuntimeID() else {
            let detail = installed.isEmpty ? L("런타임 없음") : L("런타임 없음 (설치된 런타임 \(installed.count)개, 기본값 미지정)")
            let fix = installed.isEmpty ? "tequila runtime install" : "tequila runtime default <id>"
            return [DoctorCheck(title: L("기본 런타임"), status: .warn, detail: detail, fix: fix)]
        }
        let info: RuntimeInfo
        do {
            info = try store.runtime(defaultID)
        } catch {
            return [DoctorCheck(title: L("기본 런타임"), status: .fail, detail: "\(defaultID): \(error.localizedDescription)", fix: L("tequila runtime install 또는 tequila runtime default <id>"))]
        }
        var checks = [DoctorCheck(title: L("기본 런타임"), status: .ok, detail: "\(info.id) (\(info.wineVersionString))")]

        let wine = store.wineURL(info)
        var env = environment.filter { !$0.key.hasPrefix("WINE") }
        env["WINEDEBUG"] = "-all"
        if let result = try? runner.run(ProcessRequest(executable: wine.path, arguments: ["--version"], environment: env)), result.succeeded {
            checks.append(DoctorCheck(title: L("wine 실행"), status: .ok, detail: result.trimmedOutput))
        } else {
            checks.append(DoctorCheck(title: L("wine 실행"), status: .fail, detail: L("\(wine.path) --version 실패"), fix: L("Rosetta 2 설치 여부를 확인하고, 안 되면 런타임을 다시 설치하세요")))
        }

        let quarantined = FileOps.countItems(withExtendedAttribute: "com.apple.quarantine", under: store.bundleURL(info))
        if quarantined == 0 {
            checks.append(DoctorCheck(title: L("quarantine 속성"), status: .ok, detail: L("없음")))
        } else {
            checks.append(DoctorCheck(
                title: L("quarantine 속성"), status: .warn, detail: L("\(quarantined)개 항목에 남아 있음"),
                fix: "xattr -dr com.apple.quarantine \"\(store.bundleURL(info).path)\""
            ))
        }
        return checks
    }

    func checkGUISession() -> DoctorCheck {
        let me = NSUserName()
        let console = (try? FileManager.default.attributesOfItem(atPath: "/dev/console")[.ownerAccountName] as? String) ?? "?"
        let viaSSH = environment["SSH_CONNECTION"] != nil || environment["SSH_TTY"] != nil
        let how = viaSSH ? L("SSH 세션") : L("로컬/화면 공유 세션")
        if console == me {
            return DoctorCheck(title: L("GUI 세션"), status: .ok, detail: L("콘솔 사용자 = \(me) (\(how))"))
        }
        if console == "root" {
            return DoctorCheck(
                title: L("GUI 세션"), status: .warn, detail: L("로그인한 사용자가 없음 (콘솔 사용자 root, \(how)): Wine 창이 뜨지 않을 수 있음"),
                fix: L("화면 공유로 \(me) 계정에 로그인하세요")
            )
        }
        return DoctorCheck(
            title: L("GUI 세션"), status: .warn, detail: L("콘솔 사용자 \(console) ≠ 현재 사용자 \(me) (\(how)): Wine 창이 뜨지 않을 수 있음"),
            fix: L("화면 공유로 \(me) 계정에 로그인하세요")
        )
    }

    func checkDiskSpace() -> DoctorCheck {
        guard let free = FileOps.availableCapacity(near: paths.home) else {
            return DoctorCheck(title: L("디스크 여유 공간"), status: .warn, detail: L("확인하지 못함 (\(paths.home.path))"))
        }
        let text = L("\(FileOps.formatBytes(free)) 남음 (\(paths.home.path))")
        if free < Self.lowDiskThreshold {
            return DoctorCheck(title: L("디스크 여유 공간"), status: .warn, detail: text, fix: L("10GB 이상 확보하세요. `tequila list`로 보틀별 사용량을 볼 수 있습니다"))
        }
        return DoctorCheck(title: L("디스크 여유 공간"), status: .ok, detail: text)
    }

    func checkBottles() -> DoctorCheck {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: paths.bottlesDir, includingPropertiesForKeys: nil) else {
            return DoctorCheck(title: L("보틀 상태"), status: .ok, detail: L("보틀 없음"))
        }
        let configured = entries.filter { FileOps.exists($0.appendingPathComponent("bottle.json")) }
        let broken = configured
            .filter { !FileOps.isDirectory($0.appendingPathComponent("prefix", isDirectory: true)) }
            .map(\.lastPathComponent)
            .sorted()
        if broken.isEmpty {
            return DoctorCheck(title: L("보틀 상태"), status: .ok, detail: L("보틀 \(configured.count)개, prefix 모두 있음"))
        }
        return DoctorCheck(
            title: L("보틀 상태"), status: .warn, detail: L("prefix가 없는 보틀: \(broken.joined(separator: ", "))"),
            fix: broken.map { "tequila reset \($0)" }.joined(separator: " / ")
        )
    }
}
