import Foundation

/// 이 도구가 던지는 오류. 종류에 따라 CLI 종료 코드가 정해진다.
/// - user: 사용자 입력 오류 (종료 코드 1)
/// - environment: 환경/외부 오류 — 네트워크, 런타임 없음 등 (종료 코드 2)
public struct TequilaError: Error, CustomStringConvertible, LocalizedError, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case user
        case environment
    }

    public let kind: Kind
    public let message: String

    public init(kind: Kind, message: String) {
        self.kind = kind
        self.message = message
    }

    public static func user(_ message: String) -> TequilaError {
        TequilaError(kind: .user, message: message)
    }

    public static func environment(_ message: String) -> TequilaError {
        TequilaError(kind: .environment, message: message)
    }

    public var exitCode: Int32 {
        switch kind {
        case .user: return 1
        case .environment: return 2
        }
    }

    public var description: String { message }
    public var errorDescription: String? { message }
}
