import Foundation
import Testing
@testable import TequilaKit

/// 임시 디렉터리를 TEQUILA_HOME으로 쓴다. 실제 데이터 디렉터리를 건드리지 않는다.
final class TempHome {
    let url: URL
    let paths: Paths

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tequila-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // 게임 폴더와 홈도 임시 디렉터리 안으로 — 실제 ~/games를 건드리지 않는다
        paths = Paths(home: url, gamesDir: url.appendingPathComponent("user/games"), userHome: url.appendingPathComponent("user"))
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Tests/Fixtures 경로
enum Fixtures {
    static let directory: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures", isDirectory: true)

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: directory.appendingPathComponent(name))
    }
}

/// 실행 요청을 기록하고 미리 정한 결과를 돌려주는 가짜 ProcessRunner.
final class FakeProcessRunner: ProcessRunner, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var requests: [ProcessRequest] = []
    /// 요청을 보고 결과를 정한다. nil이면 성공(0).
    var responder: (ProcessRequest) -> ProcessResult? = { _ in nil }

    func run(_ request: ProcessRequest) throws -> ProcessResult {
        record(request)
        return responder(request) ?? ProcessResult(exitCode: 0)
    }

    func start(_ request: ProcessRequest) throws -> any ProcessHandle {
        record(request)
        return FakeHandle(code: responder(request)?.exitCode ?? 0)
    }

    private func record(_ request: ProcessRequest) {
        lock.lock()
        requests.append(request)
        lock.unlock()
    }

    final class FakeHandle: ProcessHandle, @unchecked Sendable {
        let pid: Int32 = 4242
        let code: Int32
        private(set) var signals: [Int32] = []
        init(code: Int32) { self.code = code }
        func wait() -> Int32 { code }
        func sendSignal(_ signal: Int32) { signals.append(signal) }
    }
}
