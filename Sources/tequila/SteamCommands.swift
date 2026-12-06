import ArgumentParser
import Foundation
import TequilaKit

struct SteamCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "steam",
        abstract: "맥용 steamcmd로 Steam 게임의 윈도우 빌드를 받아 등록",
        discussion: """
        윈도우 Steam 클라이언트는 Wine에서 창이 빈 화면이라, Valve의 맥용 steamcmd로 게임 파일만 받는다.
        처음 한 번 `tequila steam login <계정>`으로 직접 로그인(비밀번호·Steam Guard)하면 이후에는 계정 이름만으로 받는다.
        게임 안에서 Steam 연결(업적·클라우드)은 되지 않는다. Steam 클라이언트가 꼭 있어야 하는 게임은 실행되지 않는다.

        예:
          tequila steam login myaccount
          tequila steam get 1234560          # ~/games/steam/<제목>에 받고 steam 보틀에 등록
          tequila steam get 1234560          # 다시 하면 업데이트
        """,
        subcommands: [Install.self, Login.self, Get.self]
    )

    struct Install: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "steamcmd를 받아 설치하고 자체 업데이트")

        func run() throws {
            let ctx = AppContext.make()
            let steam = SteamCMD(paths: ctx.paths, runner: ctx.runner)
            try steam.install { Console.print($0) }
            Console.print("steamcmd 자체 업데이트 (처음에는 1~2분 걸립니다)")
            let code = try steam.runInteractive(["+quit"])
            guard code == 0 else { throw TequilaError.environment("steamcmd 실행 실패 (종료 코드 \(code))") }
            Console.print("steamcmd 준비 완료. 다음: tequila steam login <계정>")
        }
    }

    struct Login: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Steam에 로그인 (비밀번호·Steam Guard는 직접 입력). 계정 이름을 기억한다"
        )

        @Argument(help: "Steam 계정 이름. 생략하면 지난번 계정")
        var account: String?

        func run() throws {
            let ctx = AppContext.make()
            var settings = try Settings.load(ctx.paths)
            guard let account = account ?? settings.steamAccount else {
                throw TequilaError.user("계정 이름을 주세요: tequila steam login <계정>")
            }
            try SteamCMD.validateAccount(account)
            let steam = SteamCMD(paths: ctx.paths, runner: ctx.runner)
            if !steam.isInstalled { try steam.install { Console.print($0) } }
            Console.print("password: 입력은 화면에 보이지 않습니다. 입력 소스를 영문(ABC)으로 두고 입력하세요.")
            Console.print("Steam Guard 코드를 묻거나 휴대폰 Steam 앱에 승인 요청이 오면 처리하세요.")
            let code = try steam.runInteractive(SteamCMD.loginArguments(account: account))
            guard code == 0 else {
                throw TequilaError.environment("로그인하지 못했습니다 (steamcmd 종료 코드 \(code)). 위 출력을 확인하고 다시 시도하세요")
            }
            settings.steamAccount = account
            try settings.save(ctx.paths)
            Console.print("로그인 정보를 저장했습니다. 이제 받기: tequila steam get <appid>")
        }
    }

    struct Get: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "윈도우 빌드를 ~/games/steam/<제목>에 받고 게임으로 등록. 이미 받은 게임이면 업데이트",
            discussion: "appid는 상점 주소 store.steampowered.com/app/<appid>/ 의 숫자"
        )

        @Argument(help: "Steam appid")
        var appid: Int

        @Option(help: "등록할 게임 id. 생략하면 제목에서 만든다")
        var id: String?

        @Option(help: "등록할 보틀")
        var bottle: String = "steam"

        @Option(help: "Steam 계정 이름. 생략하면 tequila steam login으로 저장한 계정")
        var account: String?

        @Option(help: "받을 폴더. 생략하면 ~/games/steam/<제목> (이미 받은 적 있으면 그 폴더)")
        var dir: String?

        @Flag(help: "받은 파일 전체를 다시 검사 (깨진 파일 복구)")
        var validate = false

        @Flag(name: .customLong("no-add"), help: "받기만 하고 게임으로 등록하지 않는다")
        var noAdd = false

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            let home = ctx.paths.userHome.path
            guard appid > 0 else { throw TequilaError.user("appid가 올바르지 않습니다: \(appid)") }
            let saved = try Settings.load(ctx.paths).steamAccount
            guard let account = account ?? saved else {
                throw TequilaError.user("먼저 로그인하세요: tequila steam login <계정>")
            }
            try SteamCMD.validateAccount(account)
            var bottleConfig: BottleConfig?
            if !noAdd {
                guard let config = try? BottleStore(paths: ctx.paths).load(bottle) else {
                    throw TequilaError.user("보틀이 없습니다: \(bottle) — 만들기: tequila create \(bottle) && tequila renderer \(bottle) dxvk (또는 --bottle, --no-add)")
                }
                bottleConfig = config
            }

            let steam = SteamCMD(paths: ctx.paths, runner: ctx.runner)
            if !steam.isInstalled { try steam.install { Console.print($0) } }
            let info = steam.storeInfo(appid: appid)
            if let info, !info.windows {
                Console.warning("\(info.name): 상점 정보에 윈도우 버전이 없습니다")
            }
            var target: URL
            if let dir {
                var path = HomePath.expand(dir, home: home)
                if !path.hasPrefix("/") { path = (FileManager.default.currentDirectoryPath as NSString).appendingPathComponent(path) }
                target = URL(fileURLWithPath: (path as NSString).standardizingPath, isDirectory: true)
            } else {
                target = steam.installedDirectory(appid: appid)
                    ?? steam.libraryDir.appendingPathComponent(SteamCMD.folderName(info?.name ?? "", appid: appid), isDirectory: true)
            }
            let steamapps = target.appendingPathComponent("steamapps")
            if FileOps.isDirectory(steamapps), SteamCMD.manifest(in: target, appid: appid) == nil,
               let others = try? FileManager.default.contentsOfDirectory(atPath: steamapps.path), others.contains(where: { $0.hasPrefix("appmanifest_") }) {
                throw TequilaError.user("다른 게임이 받아진 폴더입니다: \(HomePath.abbreviate(target.path, home: home)) — --dir로 다른 폴더를 주세요")
            }

            Console.print("\(info?.name ?? "앱 \(appid)") → \(HomePath.abbreviate(target.path, home: home))")
            let code = try steam.runInteractive(SteamCMD.appUpdateArguments(appid: appid, installDir: target, account: account, validate: validate))
            target = SteamCMD.restoreFolderCase(target)
            guard let manifest = SteamCMD.manifest(in: target, appid: appid), manifest.isFullyInstalled else {
                throw TequilaError.environment("""
                받기를 마치지 못했습니다 (steamcmd 종료 코드 \(code)). 위 steamcmd 출력을 확인하세요.
                로그인 정보가 없거나 만료됐으면: tequila steam login \(account)
                """)
            }
            let title = manifest.name ?? info?.name ?? target.lastPathComponent
            Console.print("받기 완료: \(title)\(manifest.buildID.map { " (빌드 \($0))" } ?? "")")
            guard let bottleConfig else { return }

            switch try steam.register(dir: target, title: title, bottle: bottle, id: id, appid: appid) {
            case .existing(let game):
                Console.print("이미 등록된 게임입니다: \(game.id) — 실행: tequila play \(game.id)")
            case .added(let game):
                Console.print("등록했습니다: \(game.id) → \(bottle) : \(game.exe)")
                if game.launcher == .nwjs {
                    LauncherCommand.explainNWJS(ctx)
                } else if bottleConfig.renderer != .dxvk {
                    Console.warning("DirectX 11 이상 게임(Unity 등)은 DXVK가 필요합니다: tequila renderer \(bottle) dxvk")
                }
                Console.print("실행: tequila play \(game.id)")
            case .noExecutable:
                Console.warning("실행 파일(.exe)을 찾지 못했습니다. tequila game add로 직접 등록하세요")
            case .ambiguous(let candidates):
                Console.warning("실행 파일 후보가 여러 개라 등록하지 않았습니다:")
                for c in candidates { Console.print("  \(c)") }
                Console.print("직접 등록: tequila game add <id> --bottle \(bottle) --exe \"\(HomePath.abbreviate(target.path, home: home))/<위 경로>\"")
            }
        }
    }
}
