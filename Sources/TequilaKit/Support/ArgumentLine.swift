import Foundation

/// 게임 실행 인자를 한 줄로 보여 주고 고치기 위한 변환 (GUI). 셸처럼 큰따옴표·작은따옴표로 공백을 묶음
public enum ArgumentLine {
    public static func split(_ text: String) throws -> [String] {
        var result: [String] = []
        var current = ""
        var inToken = false
        var quote: Character?
        var escaped = false
        for c in text {
            if escaped {
                current.append(c)
                escaped = false
                continue
            }
            if let q = quote {
                if c == q { quote = nil } else if c == "\\" && q == "\"" { escaped = true } else { current.append(c) }
                continue
            }
            switch c {
            case "\"", "'":
                quote = c
                inToken = true
            case "\\":
                escaped = true
                inToken = true
            case " ", "\t", "\n":
                if inToken { result.append(current); current = ""; inToken = false }
            default:
                current.append(c)
                inToken = true
            }
        }
        if quote != nil { throw TequilaError.user(L("따옴표가 닫히지 않았습니다: \(text)")) }
        if escaped { current.append("\\") }
        if inToken { result.append(current) }
        return result
    }

    /// split의 반대. 공백·따옴표가 있는 인자만 큰따옴표로 묶음
    public static func join(_ args: [String]) -> String {
        args.map { arg in
            if !arg.isEmpty, !arg.contains(where: { " \t\n\"'\\".contains($0) }) { return arg }
            return "\"" + arg.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }.joined(separator: " ")
    }
}

public enum ShellQuote {
    /// sh/zsh 작은따옴표 인용
    public static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
