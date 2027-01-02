import Foundation
import TequilaKit

/// 런타임·NW.js·steamcmd 같은 구성 요소와 압축 파일 추가
extension Library {
    static let runtimeTask = "@runtime"
    static let nwjsTask = "@nwjs"
    static let steamcmdTask = "@steamcmd"

    // MARK: Wine 런타임

    /// 런타임 id → 그 런타임을 쓰는 보틀 (런타임을 지정하지 않은 보틀은 기본 런타임 쪽)
    func runtimeUsage() -> [String: [String]] {
        BottleStore(paths: paths).runtimeUsage(defaultRuntime: defaultRuntimeID)
    }

    func availableRuntimes(flavor: WineFlavor, limit: Int = 8) async -> Result<[AvailableRelease], Error> {
        let paths = paths, runner = runner
        return await Task.detached {
            Result { try RuntimeManager(paths: paths, runner: runner).availableReleases(flavor: flavor, limit: limit) }
        }.value
    }

    /// 런타임 종류 선택에 보일 것. gptk는 설정에서 켰거나 이미 설치돼 있을 때만
    var visibleFlavors: [WineFlavor] {
        let showGPTK = ((try? Settings.load(paths))?.showGPTK ?? false) || runtimes.contains { $0.flavor == .gptk }
        return WineFlavor.allCases.filter { $0 != .gptk || showGPTK }
    }

    var showGPTK: Bool {
        get { (try? Settings.load(paths))?.showGPTK ?? false }
        set {
            do {
                var settings = try Settings.load(paths)
                settings.showGPTK = newValue
                try settings.save(paths)
                reload()
            } catch {
                report(error)
            }
        }
    }

    func installRuntime(version: String?, flavor: WineFlavor) {
        let paths = paths, runner = runner
        let shown = version ?? (flavor == .staging ? Pinned.wineStaging : L("최신"))
        let title = L("Wine \(flavor.rawValue) \(shown) 설치")
        runBottleTask(Self.runtimeTask, title: title, keepOnSuccess: true) { r in
            try RuntimeManager(paths: paths, runner: runner).install(version: version, flavor: flavor, events: r.install)
        }
    }

    func setDefaultRuntime(_ id: String) {
        do {
            try RuntimeStore(paths: paths).setDefault(id)
            syncSetup()
            reload()
        } catch {
            report(error)
        }
    }

    /// 휴지통으로 옮김. 쓰는 보틀이 있으면 거부됨
    func removeRuntime(_ id: String) {
        do {
            try RuntimeManager(paths: paths, runner: runner).remove(id)
            syncSetup()
            reload()
        } catch {
            report(error)
        }
    }

    // MARK: NW.js

    func nwjsVersions() -> [String] { NWJSManager(paths: paths, runner: runner).installedVersions() }

    func installNWJS() {
        let paths = paths, runner = runner
        runBottleTask(Self.nwjsTask, title: L("맥용 NW.js 설치"), keepOnSuccess: true) { r in
            let version = try NWJSManager(paths: paths, runner: runner).install(version: nil, log: r.log)
            r.log(L("NW.js \(version) 준비 완료"))
        }
    }

    // MARK: steamcmd

    var steamcmdInstalled: Bool { steam.isInstalled }

    /// 받고(없으면) 자체 업데이트함. 로그인은 하지 않음
    func updateSteamCMD() {
        let steam = steam, paths = paths
        runBottleTask(Self.steamcmdTask, title: steam.isInstalled ? L("steamcmd 업데이트") : L("steamcmd 설치"), keepOnSuccess: true) { r in
            if !steam.isInstalled { try steam.install(log: r.log) }
            r.log(L("steamcmd 자체 업데이트 (처음에는 1~2분 걸립니다)"))
            let log = paths.steamcmdDir.appendingPathComponent("tequila-update.log")
            let result = try steam.runLogged(["+quit"], log: log, onLine: r.log)
            guard result == .exited(0) else {
                throw TequilaError.environment(L("steamcmd 실행 실패: \(result)"))
            }
            r.log(L("steamcmd 준비 완료"))
        }
    }

    // MARK: 끌어다 놓기·압축 파일

    /// 창에 끌어다 놓은 파일: 압축 파일이면 풀어서 추가, exe면 게임 추가 시트
    func handleDrop(_ urls: [URL]) -> Bool {
        guard let url = urls.first else { return false }
        if Self.isTransferPackage(url) {
            pendingImport = url
            sheet = .importTransfer
            return true
        }
        if ArchiveExtractor.isArchive(url) {
            pendingArchive = url
            sheet = .addArchive
            return true
        }
        if url.pathExtension.lowercased() == "exe", !bottles.isEmpty {
            pendingExe = url
            sheet = .addGame
            return true
        }
        return false
    }

    func archiveDestination(_ archive: URL) -> URL {
        ArchiveExtractor.availableDestination(for: archive, gamesDirectory: paths.gamesDir)
    }

    /// 압축을 풀고 제목 후보와 실행 파일 후보를 돌려줌
    func extractArchive(_ archive: URL, to destination: URL, encoding: String) async throws -> (title: String, candidates: [ExeFinder.Candidate]) {
        let paths = paths, runner = runner
        return try await Task.detached {
            _ = try paths.ensureGamesDir()
            try ArchiveExtractor(runner: runner).extract(archive: archive, destination: destination, encoding: encoding)
            let title = ArchiveExtractor.suggestedTitle(in: destination)
            return (title, ExeFinder.candidates(in: destination, title: title))
        }.value
    }

    /// 다른 인코딩으로 다시 풀려고 방금 푼 폴더를 휴지통으로 보냄
    func trashExtracted(_ destination: URL) {
        do {
            _ = try FileOps.trash(destination)
        } catch {
            report(error)
        }
    }
}
