import ArgumentParser
import BottleKit
import Foundation

@main
struct BottleCLI: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "bottle",
        abstract: "macOS용 Wine 런처 — Windows 게임을 보틀(WINEPREFIX) 단위로 관리하고 실행한다.",
        discussion: """
        데이터 위치: $BOTTLE_HOME (기본 ~/Library/Application Support/bottle)
        종료 코드: 0 성공, 1 입력 오류, 2 환경/외부 오류. run/play는 Wine의 종료 코드를 그대로 돌려준다.
        """,
        subcommands: [
            RuntimeCommand.self,
            DoctorCommand.self,
        ]
    )

    /// 종료 코드를 명세(0/1/2)에 맞춘다. ArgumentParser 기본값(64)은 1로 바꾼다.
    static func main() {
        do {
            var command = try parseAsRoot()
            try command.run()
        } catch let error as BottleError {
            Console.error(error.message)
            Foundation.exit(error.exitCode)
        } catch {
            let code = exitCode(for: error)
            if code == .validationFailure {
                Console.errorRaw(fullMessage(for: error))
                Foundation.exit(1)
            }
            exit(withError: error)
        }
    }
}
