import ArgumentParser
import TequilaKit
import Foundation

struct FontsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "fonts",
        abstract: L("일본어 폰트 치환 (실험). MS Gothic/Mincho 등을 macOS 기본 일본어 폰트(Hiragino)로 바꿈")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Flag(help: ArgumentHelp(L("일본어 폰트 치환 등록")))
    var jp = false

    @Flag(help: ArgumentHelp(L("등록한 치환 값 지우기")))
    var remove = false

    @Flag(help: ArgumentHelp(L("현재 치환 값만 출력")))
    var show = false

    func validate() throws {
        if [jp, remove, show].filter({ $0 }).count != 1 {
            throw ValidationError(L("--jp, --remove, --show 중 하나를 지정하세요"))
        }
    }

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        let fonts = FontManager(paths: ctx.paths, runner: ctx.runner)
        if jp || remove {
            try fonts.applyJapaneseReplacements(bottle: name, remove: remove)
        }
        let current = try fonts.currentReplacements(bottle: name)
        if current.isEmpty {
            Console.print(L("(치환 없음)"))
        } else {
            Console.print(JapaneseFonts.registryKey)
            for (k, v) in current.sorted(by: { $0.key < $1.key }) { Console.print("  \(k) → \(v)") }
        }
        if jp { Console.print(Console.paint(L("일본어 폰트 치환을 등록했습니다. 실행 중인 게임은 다시 시작하세요."), .green)) }
    }
}

struct ExtractCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "extract",
        abstract: L("압축 해제. DLsite zip의 Shift-JIS(CP932) 파일명을 올바르게 풀기")
    )

    @Argument(help: ArgumentHelp(L("압축 파일")))
    var archive: String

    @Option(help: ArgumentHelp(L("풀 위치. 생략하면 게임 폴더(~/games) 아래 압축 파일 이름의 폴더")))
    var to: String?

    @Option(help: ArgumentHelp(L("압축 안 파일명 인코딩 (cp932, utf-8 등)")))
    var encoding: String = "cp932"

    func run() throws {
        let ctx = AppContext.make()
        let cwd = FileManager.default.currentDirectoryPath
        let expanded = (archive as NSString).expandingTildeInPath
        let source = URL(fileURLWithPath: expanded.hasPrefix("/") ? expanded : (cwd as NSString).appendingPathComponent(expanded))
        if to == nil { try ctx.paths.ensureGamesDir() }
        let destination = ArchiveExtractor.destination(for: source, to: to, currentDirectory: cwd, gamesDirectory: ctx.paths.gamesDir)
        try ArchiveExtractor(runner: ctx.runner).extract(archive: source, destination: destination, encoding: encoding)
        Console.print(L("풀었습니다: \(destination.path)"))
        let items = (try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? []
        for item in items.sorted().prefix(10) {
            Console.print("  \(item.precomposedStringWithCanonicalMapping)")
        }
        if items.count > 10 { Console.print(L("  … 외 \(items.count - 10)개")) }
        Console.print(Console.paint(L("등록 예: tequila game add <id> --bottle <보틀> --exe \"\(HomePath.abbreviate(destination.path, home: ctx.paths.userHome.path))/<실행 파일>.exe\""), .dim))
    }
}
