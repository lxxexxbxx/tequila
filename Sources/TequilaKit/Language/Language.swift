import Foundation

/// 화면과 메시지에 쓰는 언어. 맥 언어(또는 시스템 설정에서 Tequila에 정한 언어)를 따름
public enum Language: String, Sendable {
    case korean = "ko"
    case english = "en"

    public static let current = resolve(environment: ProcessInfo.processInfo.environment, preferred: Locale.preferredLanguages)

    /// `TEQUILA_LANG`(ko, en)이 있으면 그것, 없으면 맥 언어 목록에서 먼저 나오는 한국어나 영어, 둘 다 없으면 영어
    static func resolve(environment: [String: String], preferred: [String]) -> Language {
        if let forced = environment["TEQUILA_LANG"].flatMap(Language.init(rawValue:)) { return forced }
        return preferred.lazy.compactMap { tag in
            Language(rawValue: tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? "")
        }.first ?? .english
    }
}

/// 한국어로 쓴 글을 지금 언어로 바꿈. 영어는 `English.table`에서 찾음.
///
/// 화면이나 터미널에 보이는 한국어 글은 모두 이것으로 감쌈 (`scripts/check-translations.py`가 확인함).
/// 같은 한국어라도 영어가 달라야 하는 자리에는 `en`으로 따로 적음
public func L(_ text: LocalizedText, en: String? = nil) -> String {
    text.string(in: .current, override: en)
}

/// 값이 들어갈 자리를 `{0}`, `{1}`로 바꿔 둔 한국어 글
public struct LocalizedText: ExpressibleByStringInterpolation, Sendable {
    let key: String
    let arguments: [String]

    public struct StringInterpolation: StringInterpolationProtocol {
        var key = ""
        var arguments: [String] = []

        public init(literalCapacity: Int, interpolationCount: Int) {
            key.reserveCapacity(literalCapacity + interpolationCount * 3)
        }

        public mutating func appendLiteral(_ literal: String) { key += literal }

        public mutating func appendInterpolation<T>(_ value: T) {
            key += "{\(arguments.count)}"
            arguments.append(String(describing: value))
        }
    }

    public init(stringLiteral value: String) {
        key = value
        arguments = []
    }

    public init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.key
        arguments = stringInterpolation.arguments
    }

    func string(in language: Language, override: String? = nil) -> String {
        let template = language == .korean ? key : override ?? English.table[key] ?? key
        return arguments.isEmpty ? template : Self.render(template, arguments)
    }

    /// `{0}`에 값을 넣음. `{0|game|games}`는 0번 값이 1이면 앞의 낱말, 아니면 뒤의 낱말.
    /// 넣은 값은 다시 읽지 않으므로 값 안에 `{1}`이 있어도 그대로 나옴
    static func render(_ template: String, _ arguments: [String]) -> String {
        var result = ""
        var rest = Substring(template)
        while let open = rest.firstIndex(of: "{") {
            result += rest[..<open]
            let inside = rest[rest.index(after: open)...]
            guard let close = inside.firstIndex(of: "}") else {
                rest = rest[open...]
                break
            }
            let parts = inside[..<close].split(separator: "|", omittingEmptySubsequences: false)
            if let index = Int(parts[0]), arguments.indices.contains(index), parts.count == 1 || parts.count == 3 {
                result += parts.count == 1 ? arguments[index] : String(arguments[index] == "1" ? parts[1] : parts[2])
                rest = inside[inside.index(after: close)...]
            } else {
                result += "{"
                rest = inside
            }
        }
        return result + rest
    }
}
