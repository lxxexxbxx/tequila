import Foundation

/// 보틀 이름과 게임 id 규칙: ^[a-z0-9][a-z0-9_-]{0,31}$
/// 경로 조작(.., /)을 막는 목적도 있음
public enum Identifier {
    public static func isValid(_ value: String) -> Bool {
        let scalars = Array(value.unicodeScalars)
        guard !scalars.isEmpty, scalars.count <= 32 else { return false }
        func isLowerAlnum(_ s: Unicode.Scalar) -> Bool {
            ("a"..."z").contains(s) || ("0"..."9").contains(s)
        }
        guard isLowerAlnum(scalars[0]) else { return false }
        for s in scalars.dropFirst() where !(isLowerAlnum(s) || s == "_" || s == "-") {
            return false
        }
        return true
    }

    /// 제목이나 폴더 이름에서 규칙에 맞는 id를 만듦. 영숫자가 없으면 nil (예: 일본어만 있는 제목).
    public static func suggest(from text: String) -> String? {
        var out = ""
        for s in text.lowercased().unicodeScalars {
            if ("a"..."z").contains(s) || ("0"..."9").contains(s) {
                out.unicodeScalars.append(s)
            } else if !out.isEmpty, !out.hasSuffix("-") {
                out.append("-")
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        out = String(out.prefix(32))
        while out.hasSuffix("-") { out.removeLast() }
        return isValid(out) ? out : nil
    }

    /// 후보 중 첫 번째로 쓸 수 있는 id. 이미 있으면 -2, -3…을 붙임
    public static func unique(from texts: [String], fallback: String = "game", taken: Set<String>) -> String {
        let base = texts.lazy.compactMap { suggest(from: $0) }.first ?? fallback
        if !taken.contains(base) { return base }
        var n = 2
        while true {
            let suffix = "-\(n)"
            let candidate = String(base.prefix(32 - suffix.count)) + suffix
            if !taken.contains(candidate) { return candidate }
            n += 1
        }
    }

    public static func validate(_ value: String, kind: String) throws {
        guard isValid(value) else {
            throw TequilaError.user(L("\(kind) 이름이 규칙에 맞지 않습니다: '\(value)' (소문자, 숫자, _, - 만 사용, 영숫자로 시작, 최대 32자)"))
        }
    }
}

/// 환경변수 이름 규칙.
public enum EnvironmentKey {
    public static func isValid(_ key: String) -> Bool {
        guard let first = key.unicodeScalars.first else { return false }
        func isAlpha(_ s: Unicode.Scalar) -> Bool { ("a"..."z").contains(s) || ("A"..."Z").contains(s) || s == "_" }
        guard isAlpha(first) else { return false }
        return key.unicodeScalars.allSatisfy { isAlpha($0) || ("0"..."9").contains($0) }
    }

    /// "KEY=VALUE"를 나눔. 값에는 '='이 들어갈 수 있음
    public static func parseAssignment(_ text: String) throws -> (key: String, value: String) {
        guard let eq = text.firstIndex(of: "=") else {
            throw TequilaError.user(L("KEY=VALUE 형식이 아닙니다: '\(text)'"))
        }
        let key = String(text[..<eq])
        let value = String(text[text.index(after: eq)...])
        guard isValid(key) else {
            throw TequilaError.user(L("환경변수 이름이 잘못됐습니다: '\(key)'"))
        }
        return (key, value)
    }

    public static func parseAssignments(_ items: [String]) throws -> [String: String] {
        var result: [String: String] = [:]
        for item in items {
            let (k, v) = try parseAssignment(item)
            result[k] = v
        }
        return result
    }
}

/// 숫자 구성요소 단위 버전 비교. "11.6_1" → [11, 6, 1].
public enum VersionOrder {
    public static func components(_ version: String) -> [Int] {
        version.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }

    /// a < b 이면 음수, 같으면 0, 크면 양수.
    public static func compare(_ a: String, _ b: String) -> Int {
        let ca = components(a), cb = components(b)
        for i in 0..<max(ca.count, cb.count) {
            let x = i < ca.count ? ca[i] : 0
            let y = i < cb.count ? cb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
}
