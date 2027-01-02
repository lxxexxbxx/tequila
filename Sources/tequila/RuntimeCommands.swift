import ArgumentParser
import TequilaKit
import Foundation

extension WineFlavor: ExpressibleByArgument {}

struct RuntimeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "runtime",
        abstract: L("Wine 런타임(Gcenx WineHQ 빌드, GPTK 빌드) 다운로드와 관리"),
        subcommands: [Available.self, Install.self, List.self, Default.self, Remove.self]
    )

    struct Available: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("GitHub의 릴리스 목록과 asset 이름 출력"))

        @Option(help: ArgumentHelp(L("표시할 flavor (staging, devel, stable, gptk)")))
        var flavor: WineFlavor = .staging

        @Option(help: ArgumentHelp(L("표시할 릴리스 수")))
        var limit: Int = 10

        func run() throws {
            let ctx = AppContext.make()
            let manager = RuntimeManager(paths: ctx.paths, runner: ctx.runner)
            let releases = try manager.availableReleases(flavor: flavor, limit: limit)
            let installed = Set(manager.store.installed().map(\.id))
            for item in releases {
                let id = RuntimeInfo.makeID(flavor: flavor, version: item.version)
                var tags: [String] = []
                if installed.contains(id) { tags.append(Console.paint(L("설치됨"), .green)) }
                if item.release.prerelease { tags.append("prerelease") }
                if item.needsSystemGStreamer { tags.append(Console.paint(L("GStreamer 별도 필요"), .dim)) }
                let suffix = tags.isEmpty ? "" : "  [\(tags.joined(separator: ", "))]"
                Console.print(Console.paint(item.version, .bold) + "  \(item.release.publishedDate)\(suffix)")
                let chosen = item.match.asset?.name
                for asset in item.release.assets {
                    let mark = asset.name == chosen ? "*" : " "
                    Console.print("  \(mark) \(asset.name)  (\(FileOps.formatBytes(asset.size)))")
                }
                if case .ambiguous = item.match {
                    Console.print(L("    \(flavor.rawValue) 후보가 여럿, install 때 --asset으로 고르세요"))
                }
            }
            Console.print(Console.paint(L("* = \(flavor.rawValue) 설치 시 선택되는 파일"), .dim))
        }
    }

    struct Install: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("런타임 설치. version을 생략하면 검증한 버전(staging \(Pinned.wineStaging)), latest면 최신"))

        @Argument(help: ArgumentHelp(L("릴리스 버전 (예: 11.23, gptk는 3.0-3, 최신은 latest)")))
        var version: String?

        @Option(help: ArgumentHelp(L("flavor (staging, devel, stable, gptk). gptk는 애플 Game Porting Toolkit (D3DMetal 포함, Wine 7.7 기반)")))
        var flavor: WineFlavor = .staging

        @Option(help: ArgumentHelp(L("자동 매칭 대신 쓸 asset 파일 이름")))
        var asset: String?

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            let manager = RuntimeManager(paths: ctx.paths, runner: ctx.runner)
            let reporter = ProgressReporter()
            try manager.install(version: version, flavor: flavor, assetName: asset) { event in
                reporter.handle(event)
            }
        }
    }

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("설치된 런타임, 기본값, 사용 중인 보틀 수"))

        func run() throws {
            let ctx = AppContext.make()
            let store = RuntimeStore(paths: ctx.paths)
            let runtimes = store.installed()
            guard !runtimes.isEmpty else {
                Console.print(L("설치된 런타임이 없습니다. `tequila runtime install`로 설치하세요."))
                return
            }
            let defaultID = store.defaultRuntimeID()
            let usage = BottleStore(paths: ctx.paths).runtimeUsage(defaultRuntime: defaultID)
            let rows = runtimes.map { info in
                [
                    info.id,
                    info.wineVersionString,
                    info.id == defaultID ? "*" : "",
                    "\(usage[info.id]?.count ?? 0)",
                    Self.dateFormatter.string(from: info.installedAt),
                ]
            }
            Console.table(["ID", L("WINE 버전"), L("기본"), L("보틀", en: "Bottles"), L("설치 시각")], rows)
        }

        static let dateFormatter: DateFormatter = {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm"
            return f
        }()
    }

    struct Default: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("기본 런타임 지정"))

        @Argument(help: ArgumentHelp(L("런타임 id (예: staging-11.23)")))
        var id: String

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            try RuntimeStore(paths: ctx.paths).setDefault(id)
            Console.print(L("기본 런타임: \(id)"))
        }
    }

    struct Remove: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("런타임을 휴지통으로 이동. 사용 중인 보틀이 있으면 거부"))

        @Argument(help: ArgumentHelp(L("런타임 id")))
        var id: String

        @Flag(name: .shortAndLong, help: ArgumentHelp(L("확인 없이 진행")))
        var yes = false

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            let manager = RuntimeManager(paths: ctx.paths, runner: ctx.runner)
            _ = try manager.store.runtime(id)
            guard try Console.confirm(L("런타임 \(id)을(를) 휴지통으로 옮길까요?"), assumeYes: yes) else {
                Console.print(L("취소했습니다."))
                return
            }
            try manager.remove(id)
            Console.print(L("휴지통으로 옮겼습니다: \(id)"))
            if let def = manager.store.defaultRuntimeID() {
                Console.print(L("기본 런타임: \(def)"))
            }
        }
    }
}

/// 설치 진행 상황 출력.
final class ProgressReporter: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPercent = -1
    private var inProgress = false

    func handle(_ event: InstallEvent) {
        lock.lock()
        defer { lock.unlock() }
        switch event {
        case .warning(let text):
            Console.warning(text)
        case .downloading(let received, let total):
            let percent = total > 0 ? Int(received * 100 / total) : 0
            if percent != lastPercent {
                lastPercent = percent
                inProgress = true
                Console.progress(L("다운로드 중 \(percent)% (\(FileOps.formatBytes(received)) / \(FileOps.formatBytes(total)))"))
            }
        case .installed:
            if let message = event.message { Console.print(Console.paint(message, .green)) }
        default:
            if case .downloaded = event, inProgress {
                Console.endProgress()
                inProgress = false
            }
            if let message = event.message { Console.print(message) }
        }
    }
}
