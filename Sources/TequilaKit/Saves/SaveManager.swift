import Foundation

/// 게임 세이브를 게임 폴더(~/games/saves/<보틀>/)에 모은다. 게임 폴더만 옮기면 세이브도 따라가게 하기 위해서다.
///
/// - prefix의 Windows 사용자 폴더 중 `AppData`, `Saved Games`, `Documents`를 세이브 폴더로 링크한다.
///   prefix에 있던 내용은 세이브 폴더로 옮긴다 (이미 같은 파일이 있으면 세이브 폴더 쪽을 남기고 prefix 쪽은 휴지통으로).
/// - 게임이 레지스트리(HKCU\Software\<회사>)에 쓴 값은 `wine-user.reg`로 내보내고, 다른 기기에서 가져온다.
///   키 단위로 나중에 쓴 쪽이 이긴다.
public struct SaveManager: Sendable {
    public static let linkedFolders = ["AppData", "Saved Games", "Documents"]
    public static let registryFileName = "wine-user.reg"

    let paths: Paths
    let userName: String
    let trash: @Sendable (URL) throws -> Void

    public init(
        paths: Paths,
        userName: String = NSUserName(),
        trash: @escaping @Sendable (URL) throws -> Void = { _ = try FileOps.trash($0) }
    ) {
        self.paths = paths
        self.userName = userName
        self.trash = trash
    }

    public func savesDir(_ bottle: String) -> URL { paths.savesDir(bottle) }
    public func registryFile(_ bottle: String) -> URL { savesDir(bottle).appendingPathComponent(Self.registryFileName) }
    func userReg(_ bottle: String) -> URL { paths.prefixDir(bottle).appendingPathComponent("user.reg") }

    /// prefix 안의 Windows 사용자 폴더 (Wine은 macOS 사용자 이름을 쓴다). prefix가 아직 없으면 nil.
    public func profileDir(_ bottle: String) -> URL? {
        let users = paths.prefixDir(bottle).appendingPathComponent("drive_c/users", isDirectory: true)
        let preferred = users.appendingPathComponent(userName, isDirectory: true)
        if FileOps.isDirectory(preferred) { return preferred }
        let others = ((try? FileManager.default.contentsOfDirectory(atPath: users.path)) ?? [])
            .filter { !$0.hasPrefix(".") && $0 != "Public" && $0 != "Default" }
        return others.count == 1 ? users.appendingPathComponent(others[0], isDirectory: true) : nil
    }

    // MARK: - 폴더 링크

    public struct LinkResult: Sendable, Equatable {
        /// 이번에 링크를 만든 폴더
        public var linked: [String] = []
        /// prefix에 있던 내용을 세이브 폴더로 옮긴 폴더
        public var moved: [String] = []
        /// 세이브 폴더에 같은 이름이 있어 옮기지 않고 휴지통으로 보낸 prefix 쪽 항목
        public var conflicts: [String] = []
    }

    /// 링크가 없거나 다른 곳을 가리키면 바로잡는다. 이미 맞으면 아무것도 하지 않는다.
    @discardableResult
    public func ensureLinks(bottle: String) throws -> LinkResult {
        var result = LinkResult()
        guard let profile = profileDir(bottle) else { return result }
        let fm = FileManager.default
        for folder in Self.linkedFolders {
            let link = profile.appendingPathComponent(folder)
            let target = savesDir(bottle).appendingPathComponent(folder, isDirectory: true)
            switch Self.kind(link) {
            case .symlink(let destination):
                if URL(fileURLWithPath: destination).standardizedFileURL.path == target.standardizedFileURL.path {
                    continue
                }
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                try fm.removeItem(at: link) // 링크만 지운다. 가리키던 곳(예: ~/Documents)은 그대로
            case .directory:
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                if !((try? fm.contentsOfDirectory(atPath: link.path)) ?? []).isEmpty { result.moved.append(folder) }
                let left = try Self.mergeMove(from: link, into: target)
                if left.isEmpty {
                    try fm.removeItem(at: link) // 내용을 모두 옮긴 빈 디렉터리
                } else {
                    result.conflicts += left.map { "\(folder)/\($0)" }
                    try trash(link)
                }
            case .file:
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                try trash(link)
            case .missing:
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
            }
            try fm.createSymbolicLink(at: link, withDestinationURL: target)
            result.linked.append(folder)
        }
        return result
    }

    /// 폴더별 링크 상태 (true면 세이브 폴더를 가리킴). prefix가 없으면 빈 배열.
    public func linkStatus(bottle: String) -> [(folder: String, linked: Bool)] {
        guard let profile = profileDir(bottle) else { return [] }
        return Self.linkedFolders.map { folder in
            let target = savesDir(bottle).appendingPathComponent(folder).standardizedFileURL.path
            if case .symlink(let dest) = Self.kind(profile.appendingPathComponent(folder)) {
                return (folder, URL(fileURLWithPath: dest).standardizedFileURL.path == target)
            }
            return (folder, false)
        }
    }

    enum Kind: Equatable {
        case missing, file, directory
        case symlink(String)
    }

    /// 심볼릭 링크를 따라가지 않고 종류를 본다.
    static func kind(_ url: URL) -> Kind {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return .missing }
        switch attrs[.type] as? FileAttributeType {
        case .typeSymbolicLink?:
            return .symlink((try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) ?? "")
        case .typeDirectory?:
            return .directory
        default:
            return .file
        }
    }

    /// src의 내용을 dst로 옮긴다. 같은 이름이 이미 있으면 (둘 다 디렉터리면 안으로 들어가서) 옮기지 않고 남긴다.
    /// 남은 항목의 상대 경로를 돌려준다. 다 비운 하위 디렉터리는 지운다.
    static func mergeMove(from src: URL, into dst: URL, relative: String = "") throws -> [String] {
        let fm = FileManager.default
        var left: [String] = []
        for name in try fm.contentsOfDirectory(atPath: src.path).sorted() {
            let s = src.appendingPathComponent(name)
            let d = dst.appendingPathComponent(name)
            let path = relative + name
            switch (kind(s), kind(d)) {
            case (_, .missing):
                try fm.moveItem(at: s, to: d)
            case (.directory, .directory):
                let sub = try mergeMove(from: s, into: d, relative: path + "/")
                if sub.isEmpty { try fm.removeItem(at: s) } else { left += sub }
            default:
                left.append(path)
            }
        }
        return left
    }

    // MARK: - 레지스트리

    /// prefix의 게임 키를 세이브 폴더의 wine-user.reg에 반영한다. 파일에 더 새로운 키가 있으면 그대로 둔다.
    /// 반환: 파일에 들어 있는 게임 키 이름(표시용)과 이번에 바뀐 키 수.
    @discardableResult
    public func exportRegistry(bottle: String) throws -> (keys: [String], changed: Int) {
        let source = userReg(bottle)
        let existing = registryFile(bottle)
        var file = FileOps.exists(existing)
            ? WineRegistryFile(parsing: try String(contentsOf: existing, encoding: .utf8))
            : WineRegistryFile(preamble: Self.registryPreamble(bottle))
        guard let text = try? String(contentsOf: source, encoding: .utf8) else {
            return (file.sections.map(\.displayName), 0)
        }
        let gameSections = WineRegistryFile(parsing: text).sections.filter { WineRegistryFile.isGameKey($0.name) }
        let changed = file.merge(gameSections)
        if !changed.isEmpty {
            try FileManager.default.createDirectory(at: savesDir(bottle), withIntermediateDirectories: true)
            try file.render().write(to: existing, atomically: true, encoding: .utf8)
        }
        return (file.sections.map(\.displayName), changed.count)
    }

    /// 세이브 폴더의 wine-user.reg에서 prefix보다 새로운 게임 키를 user.reg에 넣는다.
    /// 넣을 것이 있을 때만 `waitForServer`로 wineserver가 끝나기를 기다린 뒤 쓴다 (실행 중이면 덮어써지므로).
    /// 반환: 가져온 키 이름(표시용).
    @discardableResult
    public func importRegistry(bottle: String, waitForServer: () throws -> Void) throws -> [String] {
        let file = registryFile(bottle)
        let target = userReg(bottle)
        guard FileOps.exists(file), FileOps.exists(target) else { return [] }
        let incoming = WineRegistryFile(parsing: try String(contentsOf: file, encoding: .utf8)).sections
            .filter { WineRegistryFile.isGameKey($0.name) }
        guard !incoming.isEmpty else { return [] }

        func pending() throws -> (WineRegistryFile, [String]) {
            var reg = WineRegistryFile(parsing: try String(contentsOf: target, encoding: .utf8))
            let changed = reg.merge(incoming)
            return (reg, changed)
        }
        guard try !pending().1.isEmpty else { return [] }
        try waitForServer()
        let (merged, changed) = try pending() // 기다리는 동안 Wine이 user.reg를 다시 썼을 수 있다
        guard !changed.isEmpty else { return [] }
        let backup = target.deletingLastPathComponent().appendingPathComponent("user.reg.tequila-bak")
        if FileOps.exists(backup) { try FileManager.default.removeItem(at: backup) }
        try FileManager.default.copyItem(at: target, to: backup)
        try merged.render().write(to: target, atomically: true, encoding: .utf8)
        let names = Dictionary(uniqueKeysWithValues: incoming.map { ($0.name, $0.displayName) })
        return changed.map { names[$0] ?? $0 }
    }

    static func registryPreamble(_ bottle: String) -> String {
        """
        WINE REGISTRY Version 2
        ;; tequila: 보틀 \(bottle)에서 게임이 HKCU\\Software에 저장한 키 (Wine user.reg 형식).
        ;; tequila init / create / reset 때 이 기기의 보틀로 가져온다. 키마다 나중에 쓴 쪽이 이긴다.


        """
    }
}
