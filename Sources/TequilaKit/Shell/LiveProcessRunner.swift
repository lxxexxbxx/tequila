import Darwin
import Foundation

/// posix_spawn으로 실제 프로세스를 띄운다.
///
/// 출력 캡처에 파이프 대신 임시 파일을 쓴다. wine이 띄운 wineserver가 파이프를 물려받아
/// 계속 열어 두면 EOF가 오지 않아 멈추는 문제를 피하기 위해서다.
public final class LiveProcessRunner: ProcessRunner, @unchecked Sendable {
    private let scratchDirectory: URL

    /// - Parameter scratchDirectory: 캡처용 임시 파일을 둘 디렉터리 (보통 $TEQUILA_HOME/cache/tmp)
    public init(scratchDirectory: URL) {
        self.scratchDirectory = scratchDirectory
    }

    public func run(_ request: ProcessRequest) throws -> ProcessResult {
        guard request.output == .capture else {
            let handle = try start(request)
            return ProcessResult(exitCode: handle.wait())
        }
        try FileManager.default.createDirectory(at: scratchDirectory, withIntermediateDirectories: true)
        let token = UUID().uuidString
        let outURL = scratchDirectory.appendingPathComponent("capture-\(token).out")
        let errURL = scratchDirectory.appendingPathComponent("capture-\(token).err")
        defer {
            try? FileManager.default.removeItem(at: outURL)
            try? FileManager.default.removeItem(at: errURL)
        }
        let handle = try spawn(request, stdoutPath: outURL.path, stderrPath: errURL.path, tee: false)
        let code = handle.wait()
        let out = (try? Data(contentsOf: outURL)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        let err = (try? Data(contentsOf: errURL)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        return ProcessResult(exitCode: code, stdout: out, stderr: err)
    }

    public func start(_ request: ProcessRequest) throws -> any ProcessHandle {
        switch request.output {
        case .capture:
            throw TequilaError.environment("내부 오류: capture 출력은 run()에서만 쓸 수 있습니다")
        case .inherit:
            return try spawn(request, stdoutPath: nil, stderrPath: nil, tee: false)
        case .discard:
            return try spawn(request, stdoutPath: "/dev/null", stderrPath: "/dev/null", tee: false)
        case .file(let url):
            return try spawn(request, stdoutPath: url.path, stderrPath: url.path, tee: false)
        case .tee(let url):
            return try spawn(request, stdoutPath: url.path, stderrPath: url.path, tee: true)
        }
    }

    // MARK: - posix_spawn

    private func spawn(_ request: ProcessRequest, stdoutPath: String?, stderrPath: String?, tee: Bool) throws -> SpawnedProcess {
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }

        // stdin: 분리 실행이거나 출력이 터미널이 아니면 /dev/null
        if request.detached || request.output != .inherit {
            posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        }
        let createFlags = O_WRONLY | O_CREAT | O_APPEND
        if let stdoutPath {
            posix_spawn_file_actions_addopen(&actions, 1, stdoutPath, createFlags, 0o644)
        }
        if let stderrPath {
            if stderrPath == stdoutPath {
                posix_spawn_file_actions_adddup2(&actions, 1, 2)
            } else {
                posix_spawn_file_actions_addopen(&actions, 2, stderrPath, createFlags, 0o644)
            }
        }
        if let cwd = request.currentDirectory {
            let rc = posix_spawn_file_actions_addchdir_np(&actions, cwd)
            if rc != 0 {
                throw TequilaError.environment("작업 디렉터리를 설정할 수 없습니다: \(cwd)")
            }
        }

        // 부모가 SIGINT를 무시하도록 바꿔 놔도 자식은 기본 동작을 갖게 한다.
        var defaults = sigset_t()
        sigemptyset(&defaults)
        for sig in [SIGINT, SIGTERM, SIGQUIT, SIGHUP, SIGPIPE] { sigaddset(&defaults, sig) }
        posix_spawnattr_setsigdefault(&attr, &defaults)
        var emptyMask = sigset_t()
        sigemptyset(&emptyMask)
        posix_spawnattr_setsigmask(&attr, &emptyMask)
        var flags = Int32(POSIX_SPAWN_SETSIGDEF) | Int32(POSIX_SPAWN_SETSIGMASK)
        if request.detached { flags |= Int32(POSIX_SPAWN_SETSID) }
        posix_spawnattr_setflags(&attr, Int16(flags))

        let env = request.environment ?? ProcessInfo.processInfo.environment
        let argv = [request.executable] + request.arguments
        let envp = env.map { "\($0.key)=\($0.value)" }.sorted()

        // tee: 자식이 쓰기 시작하기 전의 파일 크기부터 따라 읽는다.
        var tailStart: UInt64 = 0
        if tee, let stdoutPath {
            tailStart = (try? FileManager.default.attributesOfItem(atPath: stdoutPath)[.size] as? UInt64) ?? 0
        }

        var pid: pid_t = 0
        let rc = withCStringArray(argv) { cArgv in
            withCStringArray(envp) { cEnv in
                if request.executable.contains("/") {
                    return posix_spawn(&pid, request.executable, &actions, &attr, cArgv, cEnv)
                } else {
                    return posix_spawnp(&pid, request.executable, &actions, &attr, cArgv, cEnv)
                }
            }
        }
        guard rc == 0 else {
            let reason = String(cString: strerror(rc))
            throw TequilaError.environment("프로세스를 시작할 수 없습니다 (\(request.executable)): \(reason)")
        }

        let process = SpawnedProcess(pid: pid)
        if tee, let stdoutPath {
            process.attachTail(FileTail(path: stdoutPath, offset: tailStart))
        }
        return process
    }
}

/// C 문자열 배열(NULL 종료)을 만들어 넘겨준다.
private func withCStringArray<R>(_ strings: [String], _ body: (UnsafePointer<UnsafeMutablePointer<CChar>?>) -> R) -> R {
    var pointers: [UnsafeMutablePointer<CChar>?] = strings.map { strdup($0) }
    pointers.append(nil)
    defer { for p in pointers { free(p) } }
    return pointers.withUnsafeBufferPointer { body($0.baseAddress!) }
}

/// waitpid 상태값 해석 (C 매크로 WIFEXITED 등은 Swift로 들어오지 않는다).
func decodeWaitStatus(_ status: Int32) -> Int32 {
    let low = status & 0x7f
    if low == 0 {
        return (status >> 8) & 0xff
    }
    return 128 + low
}

final class SpawnedProcess: ProcessHandle, @unchecked Sendable {
    let pid: Int32
    private let lock = NSLock()
    private var exitStatus: Int32?
    private var tail: FileTail?

    init(pid: Int32) {
        self.pid = pid
    }

    func attachTail(_ tail: FileTail) {
        self.tail = tail
        tail.start()
    }

    func wait() -> Int32 {
        lock.lock()
        if let exitStatus {
            lock.unlock()
            return exitStatus
        }
        lock.unlock()

        var status: Int32 = 0
        while true {
            let r = waitpid(pid, &status, 0)
            if r == -1 && errno == EINTR { continue }
            break
        }
        let code = decodeWaitStatus(status)
        tail?.stop()
        lock.lock()
        exitStatus = code
        lock.unlock()
        return code
    }

    func sendSignal(_ signal: Int32) {
        kill(pid, signal)
    }
}

/// 파일에 덧붙는 내용을 터미널(stdout)로 흘려보낸다. tee 출력에 쓴다.
final class FileTail: @unchecked Sendable {
    private let path: String
    private var offset: UInt64
    private let lock = NSLock()
    private var stopped = false
    private let done = DispatchSemaphore(value: 0)

    init(path: String, offset: UInt64) {
        self.path = path
        self.offset = offset
    }

    func start() {
        Thread.detachNewThread { [self] in
            while true {
                self.pump()
                self.lock.lock()
                let shouldStop = self.stopped
                self.lock.unlock()
                if shouldStop { break }
                usleep(100_000)
            }
            self.pump()
            self.done.signal()
        }
    }

    func stop() {
        lock.lock()
        stopped = true
        lock.unlock()
        _ = done.wait(timeout: .now() + 2)
    }

    private func pump() {
        guard let handle = FileHandle(forReadingAtPath: path) else { return }
        defer { try? handle.close() }
        do {
            try handle.seek(toOffset: offset)
            if let data = try handle.readToEnd(), !data.isEmpty {
                offset += UInt64(data.count)
                FileHandle.standardOutput.write(data)
            }
        } catch {
            return
        }
    }
}
