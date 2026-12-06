import Foundation

/// 실행 로그: bottles/<name>/logs/<yyyyMMdd-HHmmss>-<exe 이름>.log
public enum LogWriter {
    /// 보틀당 남길 로그 수
    public static let keepCount = 20

    public struct Header: Sendable {
        public var command: [String]
        public var runtimeID: String
        public var renderer: Renderer
        public var workingDirectory: String?
        public var environment: [(key: String, value: String)]
        public var start: Date

        public init(command: [String], runtimeID: String, renderer: Renderer, workingDirectory: String?, environment: [(key: String, value: String)], start: Date) {
            self.command = command
            self.runtimeID = runtimeID
            self.renderer = renderer
            self.workingDirectory = workingDirectory
            self.environment = environment
            self.start = start
        }
    }

    static func timestamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: date)
    }

    static func isoTime(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = .current
        return f.string(from: date)
    }

    /// 파일 이름에 못 쓰는 문자를 _로 바꾼다.
    static func sanitize(_ name: String) -> String {
        let cleaned = name.map { ch -> Character in
            ch == "/" || ch == ":" || ch == "\\" || ch.isNewline ? "_" : ch
        }
        let s = String(cleaned).trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? "run" : String(s.prefix(80))
    }

    public static func fileName(date: Date, exeName: String) -> String {
        "\(timestamp(date))-\(sanitize(exeName)).log"
    }

    /// 이 도구가 만든 로그 파일 이름인지.
    public static func isManagedLogName(_ name: String) -> Bool {
        let chars = Array(name)
        guard chars.count > 16, name.hasSuffix(".log") else { return false }
        for i in 0..<8 where !chars[i].isASCII || !chars[i].isNumber { return false }
        guard chars[8] == "-" else { return false }
        for i in 9..<15 where !chars[i].isASCII || !chars[i].isNumber { return false }
        return chars[15] == "-"
    }

    static func quote(_ arg: String) -> String {
        let safe = arg.allSatisfy { $0.isLetter || $0.isNumber || "-_./:=,+@%".contains($0) }
        return safe && !arg.isEmpty ? arg : "'" + arg.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// 새 로그 파일을 만들고 머리말을 쓴다. 같은 이름이 있으면 번호를 붙인다.
    public static func create(in directory: URL, exeName: String, header: Header) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory.appendingPathComponent(fileName(date: header.start, exeName: exeName))
        var n = 2
        while FileOps.exists(url) {
            url = directory.appendingPathComponent("\(timestamp(header.start))-\(sanitize(exeName))-\(n).log")
            n += 1
        }
        var text = "# tequila 실행 로그\n"
        text += "명령: \(header.command.map(quote).joined(separator: " "))\n"
        text += "런타임: \(header.runtimeID)\n"
        text += "렌더러: \(header.renderer.rawValue)\n"
        if let wd = header.workingDirectory { text += "작업 디렉터리: \(wd)\n" }
        text += "시작: \(isoTime(header.start))\n"
        text += "환경변수:\n"
        for (k, v) in header.environment { text += "  \(k)=\(v)\n" }
        text += "----- Wine 출력 -----\n"
        try Data(text.utf8).write(to: url)
        return url
    }

    /// Wine을 거치지 않는 실행(맥용 NW.js 등)의 로그
    public static func createNative(in directory: URL, exeName: String, command: [String], runner: String, workingDirectory: String?, start: Date) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory.appendingPathComponent(fileName(date: start, exeName: exeName))
        var n = 2
        while FileOps.exists(url) {
            url = directory.appendingPathComponent("\(timestamp(start))-\(sanitize(exeName))-\(n).log")
            n += 1
        }
        var text = "# tequila 실행 로그\n"
        text += "명령: \(command.map(quote).joined(separator: " "))\n"
        text += "실행: \(runner)\n"
        if let wd = workingDirectory { text += "작업 디렉터리: \(wd)\n" }
        text += "시작: \(isoTime(start))\n"
        text += "----- 출력 -----\n"
        try Data(text.utf8).write(to: url)
        return url
    }

    public static func appendFooter(to url: URL, end: Date, exitCode: Int32) {
        let text = "----- 종료 -----\n종료: \(isoTime(end))\n종료 코드: \(exitCode)\n"
        append(text, to: url)
    }

    public static func append(_ text: String, to url: URL) {
        guard let handle = FileHandle(forWritingAtPath: url.path) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        handle.write(Data(text.utf8))
    }

    /// 최근 keep개만 남기고 오래된 로그를 지운다. 이 도구가 만든 이름의 파일에만 적용한다.
    @discardableResult
    public static func prune(_ directory: URL, keep: Int = keepCount) -> [URL] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
        let managed = names.filter(isManagedLogName).sorted(by: >)
        guard managed.count > keep else { return [] }
        let removed = managed[keep...].map { directory.appendingPathComponent($0) }
        for url in removed { FileOps.removeTemporary(url) }
        return removed
    }
}
