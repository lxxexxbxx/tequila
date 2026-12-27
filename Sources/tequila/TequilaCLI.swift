import ArgumentParser
import TequilaKit
import Foundation

@main
struct TequilaCLI: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tequila",
        abstract: "macOS용 Wine 런처 — Windows 게임을 보틀(WINEPREFIX) 단위로 관리하고 실행한다.",
        discussion: """
        데이터 위치: $TEQUILA_HOME (기본 ~/Library/Application Support/tequila)
        종료 코드: 0 성공, 1 입력 오류, 2 환경/외부 오류. run/play는 Wine의 종료 코드를 그대로 돌려준다.
        """,
        subcommands: [
            RuntimeCommand.self,
            CreateCommand.self,
            ListCommand.self,
            InfoCommand.self,
            SetCommand.self,
            EnvCommand.self,
            DllCommand.self,
            ResetCommand.self,
            DeleteCommand.self,
            OpenCommand.self,
            RunCommand.self,
            ToolCommand.self,
            KillCommand.self,
            ShellCommand.self,
            RendererCommand.self,
            MesaCommand.self,
            WebView2Command.self,
            GameCommand.self,
            PlayCommand.self,
            RecipeCommand.self,
            ClientCommand.self,
            SavesCommand.self,
            FontsCommand.self,
            ExtractCommand.self,
            ImportCommand.self,
            NWJSCommand.self,
            SteamCommand.self,
            DoctorCommand.self,
            InitCommand.self,
            ExportCommand.self,
        ]
    )

    /// 종료 코드를 명세(0/1/2)에 맞춘다. ArgumentParser 기본값(64)은 1로 바꾼다.
    static func main() {
        do {
            var command = try parseAsRoot()
            try command.run()
        } catch let error as TequilaError {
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
