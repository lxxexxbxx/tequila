import ArgumentParser
import TequilaKit
import Foundation

struct DoctorCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "doctor",
        abstract: L("실행 환경을 점검하고 항목별 OK/WARN/FAIL과 해결 방법을 출력함")
    )

    func run() throws {
        let ctx = AppContext.make()
        let checks = Doctor(paths: ctx.paths, runner: ctx.runner).run()
        Self.printChecks(checks)
        if checks.contains(where: { $0.status == .fail }) {
            throw ExitCode(2)
        }
    }

    static func printChecks(_ checks: [DoctorCheck]) {
        for check in checks {
            let tag: String
            switch check.status {
            case .ok: tag = Console.paint("[OK]  ", .green)
            case .warn: tag = Console.paint("[WARN]", .yellow)
            case .fail: tag = Console.paint("[FAIL]", .red)
            }
            Console.print("\(tag) \(check.title): \(check.detail)")
            if let fix = check.fix {
                Console.print("       → \(fix)")
            }
        }
    }
}
