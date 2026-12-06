import Foundation

/// 자식 프로세스의 stdout/stderr를 어디로 보낼지.
public enum ProcessOutput: Sendable, Equatable {
    /// 결과로 돌려받는다 (`run` 전용).
    case capture
    /// 부모의 터미널을 그대로 쓴다.
    case inherit
    /// 버린다.
    case discard
    /// 파일 끝에 덧붙인다 (stdout, stderr 모두).
    case file(URL)
    /// 파일에 쓰면서 터미널에도 보여준다.
    case tee(URL)
}

/// 실행 요청. 셸 문자열을 조합하지 않고 항상 인자 배열로 넘긴다.
public struct ProcessRequest: Sendable, Equatable {
    public var executable: String
    public var arguments: [String]
    /// nil이면 현재 프로세스 환경을 그대로 상속한다.
    public var environment: [String: String]?
    public var currentDirectory: String?
    public var output: ProcessOutput
    /// 새 세션으로 분리해 부모(터미널)가 끝나도 계속 돌게 한다. stdin은 /dev/null.
    public var detached: Bool

    public init(
        executable: String,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        currentDirectory: String? = nil,
        output: ProcessOutput = .capture,
        detached: Bool = false
    ) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.currentDirectory = currentDirectory
        self.output = output
        self.detached = detached
    }
}

public struct ProcessResult: Sendable, Equatable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String

    public init(exitCode: Int32, stdout: String = "", stderr: String = "") {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }

    public var succeeded: Bool { exitCode == 0 }

    /// 출력 앞뒤 공백을 지운 stdout.
    public var trimmedOutput: String { stdout.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// 실행 중인 프로세스.
public protocol ProcessHandle: AnyObject, Sendable {
    var pid: Int32 { get }
    /// 끝날 때까지 기다리고 종료 코드를 돌려준다. 시그널로 끝나면 128+시그널 번호.
    func wait() -> Int32
    func sendSignal(_ signal: Int32)
}

/// 모든 외부 프로세스 실행은 이 프로토콜을 거친다. 테스트에서는 가짜 구현으로 바꾼다.
public protocol ProcessRunner: Sendable {
    /// 끝날 때까지 기다리고 결과를 돌려준다.
    func run(_ request: ProcessRequest) throws -> ProcessResult
    /// 시작만 하고 바로 돌아온다.
    func start(_ request: ProcessRequest) throws -> any ProcessHandle
}
