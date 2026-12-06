import Foundation

/// Wine 레지스트리 파일(user.reg) 텍스트를 키(섹션) 단위로 다룬다.
/// 값 형식은 건드리지 않고 섹션 텍스트를 그대로 옮기므로 변환 손실이 없다.
public struct WineRegistryFile: Sendable, Equatable {
    public struct Section: Sendable, Equatable {
        /// 파일에 적힌 그대로의 키 이름 (예: `Software\\SampleDev\\Game`, 백슬래시가 두 개씩)
        public var name: String
        /// 헤더 줄부터 다음 섹션 직전까지의 원문
        public var text: String
        /// 마지막 수정 시각 (FILETIME, 100ns 단위). `#time=`이 있으면 그 값, 없으면 헤더의 유닉스 초에서 계산
        public var modified: UInt64

        /// 화면에 보여 줄 이름 (`Software\SampleDev\Game`)
        public var displayName: String {
            var out = ""
            var chars = name[...]
            while let c = chars.first {
                chars = chars.dropFirst()
                guard c == "\\", let next = chars.first else { out.append(c); continue }
                if next == "x" {
                    let hex = chars.dropFirst().prefix { $0.isHexDigit }.prefix(4)
                    if let v = UInt32(hex, radix: 16), let s = Unicode.Scalar(v) {
                        out.unicodeScalars.append(s)
                        chars = chars.dropFirst(1 + hex.count)
                        continue
                    }
                }
                out.append(next)
                chars = chars.dropFirst()
            }
            return out
        }
    }

    /// 첫 섹션 앞부분 (WINE REGISTRY Version 2, #arch= 등)
    public var preamble: String
    public var sections: [Section]

    public init(preamble: String, sections: [Section] = []) {
        self.preamble = preamble
        self.sections = sections
    }

    public init(parsing text: String) {
        var preamble = ""
        var sections: [Section] = []
        var current: (name: String, stamp: UInt64, lines: [Substring])?

        func close() {
            guard let c = current else { return }
            let text = c.lines.joined()
            var modified = c.stamp &* 10_000_000 &+ 116_444_736_000_000_000
            for line in c.lines where line.hasPrefix("#time=") {
                if let v = UInt64(line.dropFirst(6).trimmingCharacters(in: .whitespacesAndNewlines), radix: 16) { modified = v }
                break
            }
            sections.append(Section(name: c.name, text: text, modified: modified))
        }

        let pieces = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (idx, piece) in pieces.enumerated() {
            // 마지막 조각 뒤에는 줄바꿈이 없다
            let line = idx == pieces.count - 1 ? piece : Substring(piece + "\n")
            if let header = Self.parseHeader(line) {
                close()
                current = (header.name, header.stamp, [line])
            } else if current != nil {
                current!.lines.append(line)
            } else {
                preamble += line
            }
        }
        close()
        self.preamble = preamble
        self.sections = sections
    }

    /// `[키 이름] 1796539419` 형식의 헤더 줄
    static func parseHeader(_ line: Substring) -> (name: String, stamp: UInt64)? {
        let trimmed = line.trimmingCharacters(in: .newlines)
        guard trimmed.hasPrefix("["), let close = trimmed.range(of: "] ", options: .backwards) else { return nil }
        let stamp = trimmed[close.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !stamp.isEmpty, let value = UInt64(stamp) else { return nil }
        return (String(trimmed[trimmed.index(after: trimmed.startIndex)..<close.lowerBound]), value)
    }

    public func render() -> String {
        preamble + sections.map(\.text).joined()
    }

    public func section(named name: String) -> Section? {
        sections.first { $0.name == name }
    }

    /// 없거나 더 새로운 섹션만 넣는다 (키 단위로 나중에 쓴 쪽이 이긴다). 바뀐 섹션 이름을 돌려준다.
    @discardableResult
    public mutating func merge(_ incoming: [Section]) -> [String] {
        var changed: [String] = []
        for var section in incoming {
            section.text = Self.normalized(section.text)
            if let idx = sections.firstIndex(where: { $0.name == section.name }) {
                guard section.modified > sections[idx].modified else { continue }
                sections[idx] = section
            } else {
                if let last = sections.indices.last { sections[last].text = Self.normalized(sections[last].text) }
                sections.append(section)
            }
            changed.append(section.name)
        }
        return changed
    }

    /// 섹션 텍스트가 빈 줄로 끝나게 한다
    static func normalized(_ text: String) -> String {
        if text.hasSuffix("\n\n") { return text }
        if text.hasSuffix("\n") { return text + "\n" }
        return text + "\n\n"
    }

    // MARK: - 게임 키 판별

    /// HKCU\Software 아래에서 Wine/Windows가 쓰는 키. 이 밖의 회사 키를 게임 데이터로 본다.
    static let systemVendors: Set<String> = [
        "classes", "microsoft", "wine", "policies", "wow6432node", "clients", "registeredapplications",
    ]

    /// `Software\\<회사>\\...` 중 Wine/Windows 키가 아닌 것 (Unity PlayerPrefs 등)
    public static func isGameKey(_ name: String) -> Bool {
        let parts = name.components(separatedBy: "\\\\")
        guard parts.count >= 2, parts[0].lowercased() == "software", !parts[1].isEmpty else { return false }
        return !systemVendors.contains(parts[1].lowercased())
    }
}
