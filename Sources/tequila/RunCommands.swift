import ArgumentParser
import TequilaKit
import Darwin
import Foundation

extension WineTool: ExpressibleByArgument {}

/// run / play / tool이 공유하는 실행 흐름.
enum LaunchFlow {
    /// 준비 → 시작 → (기다림) → 로그 마무리. 종료 코드를 돌려줌
    static func execute(ctx: AppContext, options: LaunchOptions, quietLogPath: Bool = false) throws -> Int32 {
        let launcher = WineLauncher(paths: ctx.paths, runner: ctx.runner)
        let prepared = try launcher.prepare(options)
        for w in prepared.warnings { Console.warning(w) }
        for n in prepared.notes { Console.print(n) }

        let handle = try launcher.start(prepared)
        if options.detach {
            Console.print("PID \(handle.pid)")
            if let log = prepared.logFile { Console.print(L("로그: \(log.path)")) }
            return 0
        }
        if let log = prepared.logFile, !quietLogPath {
            Console.print(L("로그: \(log.path)"))
        }
        let code = waitForwardingInterrupt(handle) {
            Console.errorRaw(L("5초 안에 끝나지 않아 wineserver -k 실행"))
            launcher.killServer(prepared)
        }
        launcher.finish(prepared, exitCode: code)
        saveRegistry(ctx: ctx, bottle: options.bottle)
        return code
    }

    /// 게임이 레지스트리에 쓴 세이브를 세이브 폴더로 내보냄
    /// wineserver가 끝나면서 user.reg를 쓰므로 잠깐(최대 10초) 기다림
    static func saveRegistry(ctx: AppContext, bottle: String) {
        let bottles = BottleManager(paths: ctx.paths, runner: ctx.runner)
        guard let config = try? bottles.store.load(bottle) else { return }
        _ = try? bottles.waitForServer(config, timeout: 10)
        do {
            let result = try SaveManager(paths: ctx.paths).exportRegistry(bottle: bottle)
            if result.changed > 0 {
                let file = HomePath.abbreviate(SaveManager(paths: ctx.paths).registryFile(bottle).path, home: ctx.paths.userHome.path)
                Console.print(Console.paint(L("레지스트리 세이브 저장: \(file) (키 \(result.changed)개 갱신)"), .dim))
            }
        } catch {
            Console.warning(L("레지스트리 세이브 저장 실패: \(error.localizedDescription)"))
        }
    }

    /// Ctrl+C를 받으면 자식에 SIGINT를 전달하고, 5초 안에 끝나지 않으면 onTimeout (두 번째 Ctrl+C면 바로).
    static func waitForwardingInterrupt(_ handle: any ProcessHandle, onTimeout: @escaping @Sendable () -> Void) -> Int32 {
        let state = InterruptState()
        signal(SIGINT, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
        source.setEventHandler {
            switch state.interrupt() {
            case 1:
                Console.errorRaw(L("\n중단 요청: Wine에 SIGINT 전달 (5초 뒤에도 실행 중이면 wineserver -k)"))
                handle.sendSignal(SIGINT)
                DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                    if state.shouldKill() { onTimeout() }
                }
            default:
                if state.shouldKill() { onTimeout() }
            }
        }
        source.resume()
        let code = handle.wait()
        state.finish()
        source.cancel()
        signal(SIGINT, SIG_DFL)
        return code
    }
}

final class InterruptState: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var finished = false
    private var killed = false

    func interrupt() -> Int {
        lock.lock(); defer { lock.unlock() }
        count += 1
        return count
    }

    /// 아직 끝나지 않았고 kill한 적이 없으면 true (한 번만).
    func shouldKill() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !finished, !killed else { return false }
        killed = true
        return true
    }

    func finish() {
        lock.lock(); finished = true; lock.unlock()
    }
}

struct RunCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "run",
        abstract: L("exe 실행. 작업 디렉터리는 exe가 있는 디렉터리"),
        discussion: L("""
        <exe>는 macOS 경로 또는 C:\\ 로 시작하는 Windows 경로. .msi는 msiexec /i, .bat는 cmd /c로 실행함
        게임에 넘길 인자는 -- 뒤에 적음: tequila run jp Game.exe -- -fullscreen
        종료 코드는 Wine 프로세스의 종료 코드를 그대로 돌려줌
        """)
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("실행 파일 (macOS 경로 또는 C:\\ 경로)")))
    var exe: String

    @Flag(help: "WINEDEBUG=err+all,warn+module")
    var debug = false

    @Option(name: .customLong("env"), help: ArgumentHelp(L("추가 환경변수 KEY=VALUE (여러 번 가능)")))
    var env: [String] = []

    @Flag(help: ArgumentHelp(L("시작만 하고 PID와 로그 경로를 출력한 뒤 종료")))
    var detach = false

    @Flag(name: .shortAndLong, help: ArgumentHelp(L("Wine 출력을 터미널에도 표시")))
    var verbose = false

    @Argument(parsing: .postTerminator, help: ArgumentHelp(L("게임에 넘길 인자 (-- 뒤)")))
    var gameArgs: [String] = []

    func run() throws {
        let ctx = AppContext.make()
        let options = LaunchOptions(
            bottle: name, command: .executable(exe), arguments: gameArgs,
            cliEnv: try EnvironmentKey.parseAssignments(env), debug: debug, detach: detach, verbose: verbose
        )
        let code = try LaunchFlow.execute(ctx: ctx, options: options)
        if code != 0 { throw ExitCode(code) }
    }
}

struct ToolCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tool",
        abstract: L("Wine 내장 도구 실행 (winecfg, regedit, taskmgr, explorer, cmd)")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("도구 (winecfg, regedit, taskmgr, explorer, cmd)")))
    var tool: WineTool

    @Flag(help: "WINEDEBUG=err+all,warn+module")
    var debug = false

    @Flag(help: ArgumentHelp(L("시작만 하고 종료")))
    var detach = false

    @Argument(parsing: .postTerminator, help: ArgumentHelp(L("도구에 넘길 인자 (-- 뒤)")))
    var toolArgs: [String] = []

    func validate() throws {
        if tool == .cmd && detach {
            throw ValidationError(L("cmd는 터미널에서 대화형으로 실행하므로 --detach를 쓸 수 없습니다"))
        }
    }

    func run() throws {
        let ctx = AppContext.make()
        let options = LaunchOptions(bottle: name, command: .tool(tool), arguments: toolArgs, debug: debug, detach: detach)
        let code = try LaunchFlow.execute(ctx: ctx, options: options)
        if code != 0 { throw ExitCode(code) }
    }
}

struct KillCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "kill",
        abstract: L("보틀(또는 --all이면 전체)의 wineserver에 -k를 보내 Wine 프로세스를 모두 끝냄")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String?

    @Flag(help: ArgumentHelp(L("모든 보틀")))
    var all = false

    func validate() throws {
        if (name == nil) == !all {
            throw ValidationError(L("보틀 이름 또는 --all 중 하나를 지정하세요"))
        }
    }

    func run() throws {
        let ctx = AppContext.make()
        let manager = BottleManager(paths: ctx.paths, runner: ctx.runner)
        let targets = all ? manager.store.all() : [try manager.store.load(name!)]
        for config in targets {
            do {
                let result = try manager.killServer(config)
                Console.print("\(config.name): wineserver -k \(result.succeeded ? L("완료") : L("(실행 중인 wineserver 없음)"))")
            } catch let error as TequilaError {
                Console.warning("\(config.name): \(error.message)")
            }
        }
    }
}

struct ShellCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "shell",
        abstract: L("합성 환경을 적용한 채로 $SHELL 실행. PATH 앞에 런타임 bin 추가")
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    func run() throws {
        let ctx = AppContext.make()
        let manager = BottleManager(paths: ctx.paths, runner: ctx.runner)
        let config = try manager.store.load(name)
        let resolved = try manager.resolve(config)
        for w in resolved.environment.warnings { Console.warning(w) }

        var env = resolved.environment.variables
        let bin = manager.runtimes.binDirectory(resolved.runtime).path
        env["PATH"] = bin + ":" + (env["PATH"] ?? "/usr/bin:/bin")
        env["TEQUILA_BOTTLE"] = name
        let shell = env["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"

        if Console.stdinIsTTY {
            Console.print(L("보틀 \(name) 셸 (\(resolved.runtime.id)). exit로 나갑니다."))
        }
        let handle = try ctx.runner.start(ProcessRequest(
            executable: shell, environment: env,
            currentDirectory: ctx.paths.prefixDir(name).appendingPathComponent("drive_c").path,
            output: .inherit
        ))
        // 셸이 Ctrl+C를 직접 처리하도록 부모는 무시함
        signal(SIGINT, SIG_IGN)
        let code = handle.wait()
        signal(SIGINT, SIG_DFL)
        if code != 0 { throw ExitCode(code) }
    }
}
