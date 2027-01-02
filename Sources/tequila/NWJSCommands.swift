import ArgumentParser
import Foundation
import TequilaKit

extension GameLauncher: ExpressibleByArgument {}

struct NWJSCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "nwjs",
        abstract: L("맥용 NW.js 관리. RPG Maker MV/MZ 등 NW.js 게임을 Wine 없이 실행할 때 씀"),
        discussion: L("""
        윈도우용 RPG Maker MV/MZ 게임에 든 32비트 NW.js는 Wine에서 시작하자마자 죽음
        게임 본체(www/, js/)는 HTML5라서 맥용 NW.js로 게임 폴더를 열면 그대로 돌아감
        nw.dll과 package.json이 있는 게임은 import·game add 때 자동으로 NW.js 실행으로 등록됨
        """),
        subcommands: [Install.self, List.self]
    )

    struct Install: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("nwjs.io에서 맥용 NW.js를 받아 설치 (체크섬 확인)"))

        @Argument(help: ArgumentHelp(L("버전 (예: 0.121.0). 생략하면 현재 안정 버전")))
        var version: String?

        func run() throws {
            let ctx = AppContext.make()
            let v = try NWJSManager(paths: ctx.paths, runner: ctx.runner).install(version: version) { Console.print($0) }
            Console.print(L("NW.js \(v) 준비 완료"))
        }
    }

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("설치된 맥용 NW.js 버전"))

        func run() throws {
            let ctx = AppContext.make()
            let versions = NWJSManager(paths: ctx.paths, runner: ctx.runner).installedVersions()
            if versions.isEmpty {
                Console.print(L("설치된 NW.js가 없습니다: tequila nwjs install"))
            }
            for (i, v) in versions.enumerated() { Console.print(i == 0 ? L("\(v) (사용)") : v) }
        }
    }
}
