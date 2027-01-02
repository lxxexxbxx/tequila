import ArgumentParser
import Foundation
import TequilaKit

struct SavesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "saves",
        abstract: L("세이브 폴더(~/games/saves/<보틀>) 연결 확인과 레지스트리 세이브 동기화"),
        discussion: L("""
        보틀의 AppData, Saved Games, Documents는 게임 폴더의 saves/<보틀>/ 아래에 있음
        게임이 레지스트리(HKCU\\Software\\<회사>)에 저장한 값은 saves/<보틀>/wine-user.reg에 함께 보관함
        윈도우에서 가져온 세이브는 이 폴더의 같은 위치에 넣으면 됨
        예: C:\\Users\\<이름>\\AppData\\LocalLow\\<회사>\\<게임> → ~/games/saves/<보틀>/AppData/LocalLow/<회사>/<게임>

        이 명령은 링크를 바로잡고, wine-user.reg의 더 새로운 키를 보틀로 가져온 뒤, 보틀의 키를 다시 내보냄
        """)
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Flag(help: ArgumentHelp(L("세이브 폴더를 Finder로 열기")))
    var open = false

    func run() throws {
        let ctx = AppContext.make()
        let manager = BottleManager(paths: ctx.paths, runner: ctx.runner)
        _ = try manager.store.load(name)
        let saves = SaveManager(paths: ctx.paths)
        let home = ctx.paths.userHome.path
        let dir = saves.savesDir(name)

        guard saves.profileDir(name) != nil else {
            throw TequilaError.environment(L("보틀 \(name)에 prefix가 없습니다. `tequila reset \(name)`"))
        }
        let attached = try manager.attachSaves(name)
        let exported = try saves.exportRegistry(bottle: name)

        Console.print(L("세이브 폴더: \(HomePath.abbreviate(dir.path, home: home))"))
        for (folder, linked) in saves.linkStatus(bottle: name) {
            let mark = linked ? Console.paint(L("연결됨"), .green) : Console.paint(L("연결 안 됨"), .red)
            let items = ((try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent(folder).path)) ?? [])
                .filter { !$0.hasPrefix(".") }.sorted()
            Console.print("  \(folder): \(mark)\(items.isEmpty ? "" : ": " + items.prefix(8).joined(separator: ", ") + (items.count > 8 ? L(" 외 \(items.count - 8)개") : ""))")
        }
        if !attached.links.moved.isEmpty {
            Console.print(L("  prefix에 있던 \(attached.links.moved.joined(separator: ", ")) 내용을 세이브 폴더로 옮겼습니다"))
        }
        for conflict in attached.links.conflicts {
            Console.warning(L("세이브 폴더에 이미 있어 prefix 쪽을 휴지통으로 보냈습니다: \(conflict)"))
        }

        let file = HomePath.abbreviate(saves.registryFile(name).path, home: home)
        if exported.keys.isEmpty {
            Console.print(L("레지스트리 세이브: 없음"))
        } else {
            Console.print(L("레지스트리 세이브: \(file)"))
            for key in exported.keys { Console.print("  HKCU\\\(key)") }
        }
        if !attached.registry.isEmpty {
            Console.print(Console.paint(L("wine-user.reg에서 \(attached.registry.count)개 키를 보틀로 가져왔습니다"), .green))
        }
        if exported.changed > 0 {
            Console.print(Console.paint(L("보틀의 \(exported.changed)개 키를 wine-user.reg에 저장했습니다"), .green))
        }

        if open {
            _ = try ctx.runner.run(ProcessRequest(executable: "/usr/bin/open", arguments: [dir.path]))
        }
    }
}
