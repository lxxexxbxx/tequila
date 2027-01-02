import ArgumentParser
import Foundation
import TequilaKit

struct ClientCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "client",
        abstract: L("게임 클라이언트(STOVE) 설치"),
        subcommands: [Install.self]
    )

    struct Install: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: L("클라이언트를 전용 보틀에 설치"),
            discussion: L("""
            보틀 준비 → 설치 파일 받기와 확인 → 설치 → WebView2 순서로 함. 실패한 뒤 다시 실행하면 이어서 함
            설치 창이 뜨면 직접 누름. --yes여도 받은 파일이 확인한 것과 다르면 멈춤
            """)
        )

        @Argument(help: ArgumentHelp(L("클라이언트 (stove)")))
        var id: String

        @Flag(name: .shortAndLong, help: ArgumentHelp(L("묻지 않고 진행")))
        var yes = false

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            guard let client = ClientApp.known.first(where: { $0.id == id }) else {
                throw TequilaError.user(L("모르는 클라이언트입니다: \(id) (쓸 수 있는 것: \(ClientApp.known.map(\.id).joined(separator: ", ")))"))
            }
            let installer = try ClientInstaller(client: client, paths: ctx.paths, runner: ctx.runner)
            if let minimum = installer.minimumMacOS { throw TequilaError.user(L("macOS \(minimum) 이상이 필요합니다")) }
            let downloads = installer.downloads()
            guard !downloads.isEmpty else {
                Console.print(L("\(client.name)가 이미 설치돼 있습니다 (\(installer.bottle) 보틀)"))
                return
            }
            Console.print(L("받을 것:"))
            for item in downloads { Console.print("  \(item.summary)") }
            Console.print(BottleStore(paths: ctx.paths).exists(installer.bottle)
                ? L("\"\(installer.bottle)\" 보틀을 씁니다. 켜져 있는 프로그램은 끕니다") : L("\"\(installer.bottle)\" 보틀을 새로 만듭니다"))
            guard try Console.confirm(L("설치할까요?"), assumeYes: yes) else { return Console.print(L("그만두었습니다")) }
            let assumeYes = yes
            let printer = RendererEventPrinter()
            try installer.install(
                acceptDifferentFile: { file in
                    Console.warning(L("확인한 설치 파일과 다릅니다. \(client.name)가 새 버전을 냈을 수 있습니다 (\(file))"))
                    return assumeYes ? false : (try? Console.confirm(L("그래도 계속할까요?"), assumeYes: false)) ?? false
                },
                log: { Console.print($0) }, renderer: { printer.handle($0) }, progress: PrepareOutput.progress
            )
            Console.print(L("Tequila 앱에서 \(client.name)를 열고 로그인하세요"))
        }
    }
}
