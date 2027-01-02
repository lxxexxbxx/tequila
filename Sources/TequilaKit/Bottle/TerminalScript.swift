import Foundation

/// 터미널에서 보틀 환경으로 여는 것 (GUI의 "터미널에서 셸 열기"·"cmd")
public enum TerminalCommand: Sendable {
    /// $SHELL (tequila shell과 같음)
    case shell
    /// wine cmd (tequila tool cmd와 같음)
    case cmd
}

extension BottleManager {
    /// 보틀 환경을 적용해 셸이나 cmd를 띄우는 .command 스크립트.
    /// 터미널 자신의 환경 위에 tequila가 정하는 변수만 덮어씀 (WINE로 시작하는 변수는 먼저 지움)
    public func terminalScript(bottle: String, command: TerminalCommand) throws -> String {
        let config = try store.load(bottle)
        let resolved = try resolve(config, inherited: [:])
        let bin = runtimes.binDirectory(resolved.runtime).path
        let driveC = resolved.prefix.appendingPathComponent("drive_c").path
        let q = ShellQuote.quote
        var lines = [
            "#!/bin/zsh",
            "for name in $(env | awk -F= '/^WINE/{print $1}'); do unset \"$name\"; done",
        ]
        for (key, value) in resolved.environment.variables.sorted(by: { $0.key < $1.key }) {
            lines.append("export \(key)=\(q(value))")
        }
        lines.append("export PATH=\(q(bin)):\"$PATH\"")
        lines.append("export TEQUILA_BOTTLE=\(q(bottle))")
        lines.append("cd \(q(driveC)) || exit 1")
        for warning in resolved.environment.warnings {
            lines.append("echo \(q(L("경고: ") + warning))")
        }
        switch command {
        case .shell:
            lines.append("echo \(q(L("보틀 \(bottle) 셸 (\(resolved.runtime.id)). wine, wineserver를 바로 쓸 수 있습니다. exit로 나갑니다.")))")
            lines.append("exec \"${SHELL:-/bin/zsh}\" -i")
        case .cmd:
            lines.append("echo \(q(L("보틀 \(bottle)의 Windows 명령 프롬프트 (\(resolved.runtime.id)). exit로 나갑니다.")))")
            lines.append("exec wine cmd")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
