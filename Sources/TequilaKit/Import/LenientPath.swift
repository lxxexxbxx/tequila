import Foundation

/// 이름이 조금 바뀐 파일도 찾는다. 구글 드라이브 같은 곳을 거치면 `'` 등이 `_`로 바뀌기 때문이다
/// (예: `Sampler's bad day` → `Sampler_s bad day`).
public enum LenientPath {
    /// 다른 서비스가 흔히 `_`로 바꾸는 문자
    static let replaced: Set<Character> = ["'", "\"", "*", ":", "<", ">", "?", "\\", "|", "`"]

    /// 1단계 비교 키: 유니코드 정규화(NFC) + 흔히 바뀌는 문자를 `_`로
    static func key(_ s: String) -> String {
        String(s.precomposedStringWithCanonicalMapping.map { replaced.contains($0) ? "_" : $0 })
    }

    /// 2단계 비교 키: 대소문자 무시, 영숫자 이외의 ASCII 문자는 모두 `_`로
    static func loose(_ s: String) -> String {
        String(s.precomposedStringWithCanonicalMapping.lowercased().map { c in
            c.isASCII && !(c.isLetter || c.isNumber) ? "_" : c
        })
    }

    /// dir 안에서 name에 해당하는 항목 이름. 정확히 같은 것 → key가 같은 것 → loose가 같은 것 순 (후보가 하나일 때만)
    public static func child(of dir: URL, named name: String) -> URL? {
        let direct = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return nil }
        for matcher in [key, loose] {
            let target = matcher(name)
            let hits = names.filter { matcher($0) == target }
            if hits.count == 1 { return dir.appendingPathComponent(hits[0]) }
        }
        return nil
    }

    /// base 아래 상대 경로(/ 구분)를 한 단계씩 너그럽게 찾는다. 없으면 nil
    public static func resolve(_ base: URL, _ relative: String) -> URL? {
        var current = base
        for component in relative.split(separator: "/") {
            guard let next = child(of: current, named: String(component)) else { return nil }
            current = next
        }
        return current
    }
}
