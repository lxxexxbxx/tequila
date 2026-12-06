import ArgumentParser
import TequilaKit
import Foundation

extension WineFlavor: ExpressibleByArgument {}

struct RuntimeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "runtime",
        abstract: "Wine 런타임(Gcenx WineHQ 빌드) 다운로드와 관리",
        subcommands: [Available.self, Install.self, List.self, Default.self, Remove.self]
    )

    struct Available: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "GitHub의 릴리스 목록과 asset 이름 출력")

        @Option(help: "표시할 flavor (staging, devel, stable)")
        var flavor: WineFlavor = .staging

        @Option(help: "표시할 릴리스 수")
        var limit: Int = 10

        func run() throws {
            let ctx = AppContext.make()
            let manager = RuntimeManager(paths: ctx.paths, runner: ctx.runner)
            let releases = try manager.availableReleases(flavor: flavor, limit: limit)
            let installed = Set(manager.store.installed().map(\.id))
            for item in releases {
                let id = RuntimeInfo.makeID(flavor: flavor, version: item.version)
                var tags: [String] = []
                if installed.contains(id) { tags.append(Console.paint("설치됨", .green)) }
                if item.release.prerelease { tags.append("prerelease") }
                if item.needsSystemGStreamer { tags.append(Console.paint("GStreamer 별도 필요", .dim)) }
                let suffix = tags.isEmpty ? "" : "  [\(tags.joined(separator: ", "))]"
                Console.print(Console.paint(item.version, .bold) + "  \(item.release.publishedDate)\(suffix)")
                let chosen = item.match.asset?.name
                for asset in item.release.assets {
                    let mark = asset.name == chosen ? "*" : " "
                    Console.print("  \(mark) \(asset.name)  (\(FileOps.formatBytes(asset.size)))")
                }
                if case .ambiguous = item.match {
                    Console.print("    \(flavor.rawValue) 후보가 여럿 — install 때 --asset으로 고르세요")
                }
            }
            Console.print(Console.paint("* = \(flavor.rawValue) 설치 시 선택되는 파일", .dim))
        }
    }

    struct Install: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "런타임 설치. version을 생략하면 최신")

        @Argument(help: "릴리스 버전 (예: 11.23)")
        var version: String?

        @Option(help: "flavor (staging, devel, stable)")
        var flavor: WineFlavor = .staging

        @Option(help: "자동 매칭 대신 쓸 asset 파일 이름")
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
        static let configuration = CommandConfiguration(abstract: "설치된 런타임, 기본값, 사용 중인 보틀 수")

        func run() throws {
            let ctx = AppContext.make()
            let store = RuntimeStore(paths: ctx.paths)
            let runtimes = store.installed()
            guard !runtimes.isEmpty else {
                Console.print("설치된 런타임이 없습니다. `tequila runtime install`로 설치하세요.")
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
            Console.table(["ID", "WINE 버전", "기본", "보틀", "설치 시각"], rows)
        }

        static let dateFormatter: DateFormatter = {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm"
            return f
        }()
    }

    struct Default: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "기본 런타임 지정")

        @Argument(help: "런타임 id (예: staging-11.23)")
        var id: String

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            try RuntimeStore(paths: ctx.paths).setDefault(id)
            Console.print("기본 런타임: \(id)")
        }
    }

    struct Remove: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "런타임을 휴지통으로 이동. 사용 중인 보틀이 있으면 거부")

        @Argument(help: "런타임 id")
        var id: String

        @Flag(name: .shortAndLong, help: "확인 없이 진행")
        var yes = false

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            let manager = RuntimeManager(paths: ctx.paths, runner: ctx.runner)
            _ = try manager.store.runtime(id)
            guard try Console.confirm("런타임 \(id)을(를) 휴지통으로 옮길까요?", assumeYes: yes) else {
                Console.print("취소했습니다.")
                return
            }
            try manager.remove(id)
            Console.print("휴지통으로 옮겼습니다: \(id)")
            if let def = manager.store.defaultRuntimeID() {
                Console.print("기본 런타임: \(def)")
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
        case .selected(let version, let asset):
            Console.print("릴리스 \(version): \(asset.name) (\(FileOps.formatBytes(asset.size)))")
        case .alreadyInstalled(let info):
            Console.print("이미 설치됨: \(info.id) (\(info.wineVersionString))")
        case .warning(let text):
            Console.warning(text)
        case .usingCachedDownload(let url):
            Console.print("캐시 사용: \(url.lastPathComponent)")
        case .downloading(let received, let total):
            let percent = total > 0 ? Int(received * 100 / total) : 0
            if percent != lastPercent {
                lastPercent = percent
                inProgress = true
                Console.progress("다운로드 중 \(percent)% (\(FileOps.formatBytes(received)) / \(FileOps.formatBytes(total)))")
            }
        case .downloaded:
            if inProgress { Console.endProgress() }
            inProgress = false
            Console.print("다운로드 완료")
        case .verified(let sha, let checked):
            Console.print(checked ? "sha256 일치: \(sha)" : "sha256 (API digest 없음, 기록만): \(sha)")
        case .extracting:
            Console.print("압축 해제 중…")
        case .removedQuarantine:
            Console.print("quarantine 속성 제거")
        case .checkingWine(let url):
            Console.print("wine 확인: \(url.lastPathComponent) --version")
        case .installed(let info, let madeDefault):
            Console.print(Console.paint("설치 완료: \(info.id) (\(info.wineVersionString))", .green))
            if madeDefault { Console.print("기본 런타임으로 지정했습니다.") }
        }
    }
}
