import ArgumentParser
import Foundation
import TequilaKit

struct ImportCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "import",
        abstract: L("윈도우에서 만든 전송 폴더(tequila-export.ps1)의 게임·세이브·레지스트리를 들이고 게임 등록"),
        discussion: L("""
        윈도우에서 (PowerShell):
          powershell -ExecutionPolicy Bypass -File tequila-export.ps1 -Games "D:\\Games\\RJ01234567" -Out E:\\tequila-transfer
        맥에서:
          tequila import /Volumes/<드라이브>/tequila-transfer --bottle jp

        게임 폴더는 ~/games/<이름>으로, 세이브는 ~/games/saves/<보틀>/ 아래 원래 위치(AppData/... 등)로 복사함
        이미 있는 파일은 덮어쓰지 않음. --update를 주면 윈도우 쪽이 더 새로운 파일만 바꾸고 기존 파일은 휴지통으로 보냄
        여러 번 실행해도 안전함
        """)
    )

    @Argument(help: ArgumentHelp(L("전송 폴더 (manifest.json이 있는 폴더)")))
    var package: String

    @Option(help: ArgumentHelp(L("게임을 넣을 보틀. 보틀이 하나뿐이면 생략 가능")))
    var bottle: String?

    @Flag(help: ArgumentHelp(L("이미 있는 파일 중 윈도우 쪽이 더 새로운 것은 바꿈 (기존 파일은 휴지통으로)")))
    var update = false

    @Flag(help: ArgumentHelp(L("복사하지 않고 무엇을 어디로 옮길지만 출력")))
    var dryRun = false

    @Flag(name: .shortAndLong, help: ArgumentHelp(L("실행 파일을 묻지 않고 가장 그럴듯한 것으로 고름")))
    var yes = false

    func run() throws {
        let ctx = AppContext.make()
        let home = ctx.paths.userHome.path
        let expanded = (package as NSString).expandingTildeInPath
        let packageURL = URL(fileURLWithPath: expanded.hasPrefix("/") ? expanded : (FileManager.default.currentDirectoryPath as NSString).appendingPathComponent(expanded), isDirectory: true)
        let manifest = try TransferManifest.load(from: packageURL)
        let bottleName = try resolveBottle(ctx)
        let savesDir = ctx.paths.savesDir(bottleName)
        func short(_ url: URL) -> String { HomePath.abbreviate(url.path, home: home) }

        if dryRun {
            let importer = WindowsImporter(paths: ctx.paths, runner: ctx.runner)
            let existingKeys = WindowsImporter.registryKeys(in: ctx.paths.prefixDir(bottleName).appendingPathComponent("user.reg"))
            Console.print(L("전송 폴더: \(packageURL.path) (만든 시각 \(manifest.createdAt ?? "?"))"))
            Console.print(L("보틀: \(bottleName)"))
            for game in manifest.games {
                let (dest, nested) = importer.locateGameDir(game)
                let hasDir = FileOps.isDirectory(dest)
                Console.print()
                Console.print(Console.paint("\(game.displayTitle) [\(game.engine ?? "unknown")]", .bold))
                if let source = WindowsImporter.gameSource(game, package: packageURL) {
                    Console.print(L("  게임 폴더 → \(short(dest))\(hasDir ? L(" (이미 있음: 없는 파일만 복사)") : "")"))
                    printCandidates(ExeFinder.candidates(in: source, title: game.title))
                } else if hasDir {
                    Console.print(L("  게임 폴더: \(short(dest)) (\(nested ? L("찾음") : L("이미 있음")))"))
                    printCandidates(ExeFinder.candidates(in: dest, title: game.title))
                } else {
                    Console.print(Console.paint(L("  게임 폴더: 못 찾음, \(short(dest)) 또는 ~/games/<아무 폴더>/\(game.name)에 두면 등록됩니다"), .yellow))
                }
                for save in game.saves {
                    let found = LenientPath.resolve(packageURL, save.package) != nil
                    let line = L("  세이브 → \(short(savesDir.appendingPathComponent(save.profilePath)))\(save.reason.map { ": \($0)" } ?? "")")
                    Console.print(found ? line : Console.paint(line + L(" (전송 폴더에 없음)"), .yellow))
                }
                for save in game.gameSaves {
                    let found = LenientPath.resolve(packageURL, save.package) != nil
                    let line = L("  게임 폴더 안 세이브 → \(hasDir ? short(dest.appendingPathComponent(save.path)) : save.path + L(" (게임 폴더가 없어 넣지 못함)"))")
                    Console.print(found && hasDir ? line : Console.paint(line + (found ? "" : L(" (전송 폴더에 없음)")), .yellow))
                }
                for reg in game.registry {
                    let found = LenientPath.resolve(packageURL, reg.file) != nil
                    var line = L("  레지스트리 → 보틀 \(bottleName): \(reg.key)")
                    if !found { line += L(" (전송 폴더에 없음)") }
                    else if WindowsImporter.contains(existingKeys, key: reg.key) {
                        line += update ? L(" (이미 있음: 덮어씀)") : L(" (이미 있음: 건너뜀, --update면 덮어씀)")
                    }
                    Console.print(found ? line : Console.paint(line, .yellow))
                }
            }
            for save in manifest.extraSaves {
                Console.print(L("추가 세이브 → \(short(savesDir.appendingPathComponent(save.profilePath)))"))
            }
            Console.print()
            Console.print(L("(--dry-run: 아무것도 바꾸지 않았습니다)"))
            return
        }

        defer { ctx.syncSetup() }
        let interactive = Console.stdinIsTTY && !yes
        let options = WindowsImporter.Options(bottle: bottleName, replaceOlder: update) { game, candidates in
            guard interactive else { return candidates.first }
            return ImportCommand.ask(game: game, candidates: candidates)
        }
        let report = try WindowsImporter(paths: ctx.paths, runner: ctx.runner)
            .run(package: packageURL, options: options) { Console.print("• \($0)") }

        Console.print()
        for game in report.games {
            Console.print(Console.paint(game.title, .bold) + "  \(short(game.gameDir))")
            var parts: [String] = []
            if game.copiedFiles > 0 { parts.append(L("게임 파일 \(game.copiedFiles)개 복사")) }
            if game.saveFiles > 0 { parts.append(L("세이브 파일 \(game.saveFiles)개")) }
            if game.gameSaveFiles > 0 { parts.append(L("게임 폴더 안 세이브 파일 \(game.gameSaveFiles)개")) }
            if game.replacedFiles > 0 { parts.append(L("\(game.replacedFiles)개 새것으로 교체")) }
            if game.skippedFiles > 0 { parts.append(L("이미 있어 건너뜀 \(game.skippedFiles)개")) }
            if !game.registryKeys.isEmpty { parts.append(L("레지스트리 키 \(game.registryKeys.count)개")) }
            if !game.registrySkipped.isEmpty { parts.append(L("이미 있는 레지스트리 키 \(game.registrySkipped.count)개 건너뜀 (--update면 덮어씀)")) }
            if !parts.isEmpty { Console.print("  " + parts.joined(separator: ", ")) }
            if let id = game.gameID {
                Console.print("  \(game.alreadyRegistered ? L("이미 등록됨") : L("등록")): \(id) → \(game.exe ?? "")")
                if !game.alreadyRegistered, game.launcher == .nwjs { LauncherCommand.explainNWJS(ctx) }
                Console.print(Console.paint(L("  실행: tequila play \(id)"), .dim))
            }
            for w in game.warnings { Console.warning(w) }
        }
        if report.extraSaveFiles > 0 { Console.print(L("추가 세이브 파일 \(report.extraSaveFiles)개")) }
        Console.print(Console.paint(L("세이브 폴더: \(short(savesDir))"), .dim))
    }

    func resolveBottle(_ ctx: AppContext) throws -> String {
        let store = BottleStore(paths: ctx.paths)
        if let bottle {
            guard store.exists(bottle) else {
                throw TequilaError.user(L("보틀 없음: \(bottle), 먼저 만드세요: tequila create \(bottle) --jp"))
            }
            return bottle
        }
        let all = store.all().map(\.name)
        if all.count == 1 { return all[0] }
        if all.isEmpty { throw TequilaError.user(L("보틀이 없습니다. 먼저 만드세요: tequila create jp --jp")) }
        throw TequilaError.user(L("보틀이 여러 개입니다. --bottle로 지정하세요: \(all.joined(separator: ", "))"))
    }

    func printCandidates(_ candidates: [ExeFinder.Candidate]) {
        guard let first = candidates.first else {
            Console.print(L("  실행 파일: 찾지 못함"))
            return
        }
        Console.print(L("  실행 파일: \(first.relativePath)\(ExeFinder.isAmbiguous(candidates) ? L(" (후보 여럿, 가져올 때 묻습니다)") : "")"))
        for other in candidates.dropFirst().prefix(3) { Console.print(Console.paint(L("    후보: \(other.relativePath)"), .dim)) }
    }

    static func ask(game: TransferManifest.Game, candidates: [ExeFinder.Candidate]) -> ExeFinder.Candidate? {
        let shown = Array(candidates.prefix(9))
        Console.print(L("\(game.displayTitle): 실행 파일을 고르세요"))
        for (i, c) in shown.enumerated() { Console.print("  \(i + 1)) \(c.relativePath)") }
        Console.print(L("  0) 등록하지 않음"))
        while true {
            FileHandle.standardOutput.write(Data(L("번호 [1]: ").utf8))
            guard let line = readLine()?.trimmingCharacters(in: .whitespaces) else { return shown.first }
            if line.isEmpty { return shown.first }
            if let n = Int(line) {
                if n == 0 { return nil }
                if (1...shown.count).contains(n) { return shown[n - 1] }
            }
        }
    }
}
