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
        public var recipe: RecipeLayer?

        public init(command: [String], runtimeID: String, renderer: Renderer, workingDirectory: String?, environment: [(key: String, value: String)], start: Date, recipe: RecipeLayer? = nil) {
            self.command = command
            self.runtimeID = runtimeID
            self.renderer = renderer
            self.workingDirectory = workingDirectory
            self.environment = environment
            self.start = start
            self.recipe = recipe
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

    /// 파일 이름에 못 쓰는 문자를 _로 바꿈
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

    /// 새 로그 파일을 만들고 머리말을 씀. 같은 이름이 있으면 번호를 붙임
    public static func create(in directory: URL, exeName: String, header: Header) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory.appendingPathComponent(fileName(date: header.start, exeName: exeName))
        var n = 2
        while FileOps.exists(url) {
            url = directory.appendingPathComponent("\(timestamp(header.start))-\(sanitize(exeName))-\(n).log")
            n += 1
        }
        var text = L("# tequila 실행 로그\n")
        text += L("명령: \(header.command.map(quote).joined(separator: " "))\n")
        text += L("런타임: \(header.runtimeID)\n")
        text += L("렌더러: \(header.renderer.rawValue)\n")
        if let wd = header.workingDirectory { text += L("작업 디렉터리: \(wd)\n") }
        text += L("시작: \(isoTime(header.start))\n")
        if let recipe = header.recipe {
            text += L("레시피: \(recipe.recipe)\n")
            for (k, v) in recipe.env.sorted(by: { $0.key < $1.key }) { text += "  \(k)=\(v)\n" }
            if !recipe.dllOverrides.isEmpty { text += "  DLL \(DllOverrides.serialize(recipe.dllOverrides))\n" }
        }
        text += L("환경변수:\n")
        for (k, v) in header.environment { text += "  \(k)=\(v)\n" }
        text += L("----- Wine 출력 -----\n")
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
        var text = L("# tequila 실행 로그\n")
        text += L("명령: \(command.map(quote).joined(separator: " "))\n")
        text += L("실행: \(runner)\n")
        if let wd = workingDirectory { text += L("작업 디렉터리: \(wd)\n") }
        text += L("시작: \(isoTime(start))\n")
        text += L("----- 출력 -----\n")
        try Data(text.utf8).write(to: url)
        return url
    }

    public static func appendFooter(to url: URL, end: Date, exitCode: Int32) {
        let text = L("----- 종료 -----\n종료: \(isoTime(end))\n종료 코드: \(exitCode)\n")
        append(text, to: url)
    }

    public static func append(_ text: String, to url: URL) {
        guard let handle = FileHandle(forWritingAtPath: url.path) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        handle.write(Data(text.utf8))
    }

    /// 최근 keep개만 남기고 오래된 로그를 지움. 이 도구가 만든 이름의 파일에만 적용함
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

extension LogWriter {
    /// 게임 실행 로그 (새것부터). Wine 게임은 exe 이름, NW.js 게임은 게임 id로 남음
    public static func logs(for game: GameProfile, paths: Paths) -> [URL] {
        let name: String
        switch game.launcher {
        case .nwjs:
            name = game.id
        case .wine:
            let file = game.exe.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? game.exe
            if let dot = file.lastIndex(of: "."), dot != file.startIndex { name = String(file[..<dot]) } else { name = file }
        }
        return logs(in: paths.logsDir(game.bottle), exeName: name)
    }

    /// 폴더에서 exeName으로 남은 로그 (새것부터)
    public static func logs(in directory: URL, exeName: String) -> [URL] {
        let suffix = "-\(sanitize(exeName)).log"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names
            .filter { isManagedLogName($0) && String($0.dropFirst(15)) == suffix }
            .sorted(by: >)
            .map { directory.appendingPathComponent($0) }
    }

    /// 로그 끝부분 (최대 maxBytes)
    public static func tail(of url: URL, maxBytes: Int = 200_000) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: start)
        let data = (try? handle.readToEnd()) ?? Data()
        var text = String(decoding: data, as: UTF8.self)
        if start > 0, let newline = text.firstIndex(of: "\n") { text = String(text[text.index(after: newline)...]) }
        return text
    }
}
