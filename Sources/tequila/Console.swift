import TequilaKit
import Darwin
import Foundation

/// 터미널 출력 도우미.
enum Console {
    static let stdoutIsTTY = isatty(STDOUT_FILENO) != 0
    static let stderrIsTTY = isatty(STDERR_FILENO) != 0
    static let stdinIsTTY = isatty(STDIN_FILENO) != 0

    static func print(_ text: String = "") {
        Swift.print(text)
        fflush(stdout)
    }

    static func error(_ message: String) {
        errorRaw(L("오류: \(message)"))
    }

    static func warning(_ message: String) {
        errorRaw("\(paint(L("경고:"), .yellow, tty: stderrIsTTY)) \(message)")
    }

    static func errorRaw(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }

    enum Color: String {
        case red = "31"
        case green = "32"
        case yellow = "33"
        case dim = "2"
        case bold = "1"
    }

    static func paint(_ text: String, _ color: Color, tty: Bool = stdoutIsTTY) -> String {
        tty ? "\u{1B}[\(color.rawValue)m\(text)\u{1B}[0m" : text
    }

    /// 한 줄 진행 표시 (TTY에서만 덮어씀).
    static func progress(_ text: String) {
        if stdoutIsTTY {
            FileHandle.standardOutput.write(Data("\r\u{1B}[2K\(text)".utf8))
        }
    }

    static func endProgress() {
        if stdoutIsTTY {
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
    }

    /// 확인 프롬프트. --yes면 묻지 않음. 터미널이 아니면 --yes를 요구함
    static func confirm(_ question: String, assumeYes: Bool) throws -> Bool {
        if assumeYes { return true }
        guard stdinIsTTY else {
            throw TequilaError.user(L("확인이 필요한 작업입니다. 터미널에서 실행하거나 --yes를 붙이세요"))
        }
        FileHandle.standardOutput.write(Data("\(question) [y/N] ".utf8))
        guard let answer = readLine()?.trimmingCharacters(in: .whitespaces).lowercased() else { return false }
        return answer == "y" || answer == "yes"
    }

    /// 열 너비를 맞춘 표 출력. 한글(전각) 폭을 2로 계산함
    static func table(_ header: [String], _ rows: [[String]]) {
        let all = [header] + rows
        var widths = Array(repeating: 0, count: header.count)
        for row in all {
            for (i, cell) in row.enumerated() where i < widths.count {
                widths[i] = max(widths[i], displayWidth(cell))
            }
        }
        func line(_ row: [String]) -> String {
            row.enumerated().map { i, cell in
                i == row.count - 1 ? cell : cell + String(repeating: " ", count: widths[i] - displayWidth(cell))
            }.joined(separator: "  ")
        }
        print(paint(line(header), .bold))
        for row in rows { print(line(row)) }
    }

    static func displayWidth(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { sum, s in
            let v = s.value
            let wide = (0x1100...0x115F).contains(v) || (0x2E80...0xA4CF).contains(v) || (0xAC00...0xD7A3).contains(v)
                || (0xF900...0xFAFF).contains(v) || (0xFE30...0xFE4F).contains(v) || (0xFF00...0xFF60).contains(v)
                || (0xFFE0...0xFFE6).contains(v)
            return sum + (wide ? 2 : 1)
        }
    }
}

/// 명령마다 쓰는 공통 객체.
struct AppContext {
    let paths: Paths
    let runner: LiveProcessRunner

    static func make() -> AppContext {
        let paths = Paths.resolve()
        return AppContext(paths: paths, runner: LiveProcessRunner(scratchDirectory: paths.tmpDir))
    }
}
