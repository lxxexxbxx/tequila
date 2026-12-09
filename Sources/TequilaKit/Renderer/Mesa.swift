import Foundation

/// components/mesa/<버전>/component.json, x64/·x86/에 opengl32.dll·libgallium_wgl.dll
///
/// Wine이 macOS에서 주는 OpenGL은 낡은 2.1 컨텍스트라 GLSL 330을 못 쓴다. OpenGL 3.3 이상이 필요한 게임
/// (카오스 제로 나이트메어: “version '330' is not supported” 뒤 종료)은 윈도우용 Mesa(pal1000/mesa-dist-win)의
/// opengl32를 native로 쓰고 zink(OpenGL → Vulkan)로 돌리면 KosmicKrisp 위에서 OpenGL 4.5가 된다 (docs/NOTES.md STOVE 절)
public struct MesaComponent: Codable, Equatable, Sendable {
    /// 릴리스 태그 (예: 26.3.1)
    public var version: String
    public var assetURL: String
    public var sha256: String
    public var installedAt: Date

    /// 보틀에 넣는 파일 (x64 → system32, x86 → syswow64)
    public static let files = ["opengl32.dll", "libgallium_wgl.dll"]
    public static let slots: [(archDir: String, windowsDir: String)] = [("x64", "system32"), ("x86", "syswow64")]

    public static let dllOverrides = ["opengl32": "n,b"]
    /// zink로 돌리고, 게임이 요구하는 GL·GLSL 버전을 알린다 (zink가 스스로 알리는 버전은 KosmicKrisp에서 낮게 잡힌다)
    public static let environment = [
        "GALLIUM_DRIVER": "zink",
        "MESA_GL_VERSION_OVERRIDE": "4.5COMPAT",
        "MESA_GLSL_VERSION_OVERRIDE": "450",
    ]

    /// 릴리스 asset 이름 (`mesa3d-26.3.1-release-msvc.7z`)
    public static func assetName(tag: String) -> String { "mesa3d-\(tag)-release-msvc.7z" }
}

/// Mesa 받기·보틀에 켜고 끄기. 켜면 보틀 prefix의 system32·syswow64에 opengl32를 넣고(원본은 백업),
/// 끄면 원본으로 되돌린다. 오버라이드·환경변수는 `RendererOverrides`가 `mesaVersion`을 보고 넣는다
public final class MesaManager: Sendable {
    public static let owner = "pal1000"
    public static let repo = "mesa-dist-win"
    static let backupDirName = ".bottle-backup/mesa"

    let paths: Paths
    let runner: any ProcessRunner
    let github: GitHubReleaseClient

    public init(paths: Paths, runner: any ProcessRunner, github: GitHubReleaseClient = GitHubReleaseClient()) {
        self.paths = paths
        self.runner = runner
        self.github = github
    }

    /// 설치된 것, 새 버전부터
    public func installed() -> [MesaComponent] {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: paths.mesaRoot, includingPropertiesForKeys: nil) else { return [] }
        return entries
            .compactMap { try? JSONFile.read(MesaComponent.self, from: $0.appendingPathComponent("component.json")) }
            .filter { isComplete(paths.mesaDir($0.version)) }
            .sorted { VersionOrder.compare($0.version, $1.version) > 0 }
    }

    func isComplete(_ dir: URL) -> Bool {
        MesaComponent.slots.allSatisfy { slot in
            MesaComponent.files.allSatisfy { FileOps.exists(dir.appendingPathComponent("\(slot.archDir)/\($0)")) }
        }
    }

    /// 설치된 최신을 쓰고, 없으면 검증한 판(`Pinned.mesa`), 그것이 GitHub에 없으면 최신 릴리스를 받는다 (같은 크기의 파일이 캐시에 있으면 다시 받지 않는다)
    public func ensure(events: @escaping @Sendable (RendererEvent) -> Void) throws -> MesaComponent {
        if let newest = installed().first {
            events(.info("Mesa \(newest.version) 사용 (이미 받음)"))
            return newest
        }
        let seen = try github.releases(owner: Self.owner, repo: Self.repo)
        guard let (release, asset) = Self.pick(seen) else {
            let known = seen.prefix(5).map(\.tagName).joined(separator: ", ")
            throw TequilaError.environment("\(Self.owner)/\(Self.repo)에서 msvc판 Mesa 릴리스를 찾지 못했습니다. 최근 릴리스: \(known)")
        }
        events(.info("Mesa \(release.tagName): \(asset.name) (\(FileOps.formatBytes(asset.size)))"))
        try FileManager.default.createDirectory(at: paths.downloadsDir, withIntermediateDirectories: true)
        let archive = paths.downloadsDir.appendingPathComponent(asset.name)
        if FileOps.fileSize(archive) != asset.size {
            guard let url = URL(string: asset.browserDownloadURL) else {
                throw TequilaError.environment("asset URL이 잘못됐습니다: \(asset.browserDownloadURL)")
            }
            try Downloader.download(from: url, to: archive) { received, total in
                events(.downloading(received: received, total: total > 0 ? total : asset.size))
            }
            events(.downloaded)
        }
        let sha = try FileOps.sha256(of: archive)
        if let expected = Pinned.expectedSHA256(for: asset), expected != sha {
            _ = try? FileOps.trash(archive)
            throw TequilaError.environment("Mesa sha256 불일치 (기대 \(expected), 실제 \(sha)). 받은 파일은 휴지통으로 옮겼습니다")
        }
        events(.verified(sha256: sha, checkedAgainstDigest: Pinned.expectedSHA256(for: asset) != nil))
        let component = try install(archive: archive, version: release.tagName, assetURL: asset.browserDownloadURL, sha256: sha)
        events(.info("Mesa \(component.version) 설치 완료"))
        return component
    }

    /// 7z에서 필요한 DLL만 풀어 components/mesa/<버전>으로 옮긴다 (macOS tar(bsdtar)가 7z를 읽는다)
    func install(archive: URL, version: String, assetURL: String, sha256: String) throws -> MesaComponent {
        let work = try paths.makeTemporaryDirectory(prefix: "mesa")
        defer { FileOps.removeTemporary(work) }
        let staging = work.appendingPathComponent(version, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let members = MesaComponent.slots.flatMap { slot in MesaComponent.files.map { "\(slot.archDir)/\($0)" } }
        let result = try runner.run(ProcessRequest(
            executable: "/usr/bin/tar", arguments: ["-xf", archive.path, "-C", staging.path] + members
        ))
        guard result.succeeded, isComplete(staging) else {
            throw TequilaError.environment("Mesa 압축에서 \(members.joined(separator: ", "))을 풀지 못했습니다: \(result.stderr.suffix(400))")
        }
        let component = MesaComponent(version: version, assetURL: assetURL, sha256: sha256, installedAt: Date())
        try JSONFile.write(component, to: staging.appendingPathComponent("component.json"))
        try FileManager.default.createDirectory(at: paths.mesaRoot, withIntermediateDirectories: true)
        let final = paths.mesaDir(version)
        if FileOps.exists(final) { try FileOps.trash(final) }
        try FileManager.default.moveItem(at: staging, to: final)
        return component
    }

    /// msvc판 7z가 있는 정식 릴리스 중 버전이 가장 높은 것. 게시일로 고르지 않는다:
    /// 이전 계열의 수정판(26.2.8)이 새 계열(26.3.1)보다 늦게 나온다
    /// 검증한 판이 있으면 그것, 없으면 최신
    static func pick(_ releases: [GitHubRelease]) -> (GitHubRelease, GitHubAsset)? {
        latest(releases.filter { $0.tagName == Pinned.mesa }) ?? latest(releases)
    }

    static func latest(_ releases: [GitHubRelease]) -> (GitHubRelease, GitHubAsset)? {
        releases
            .filter { !$0.draft && !$0.prerelease }
            .compactMap { r in r.assets.first { $0.name == MesaComponent.assetName(tag: r.tagName) }.map { (r, $0) } }
            .max { VersionOrder.compare($0.0.tagName, $1.0.tagName) < 0 }
    }

    // MARK: - 보틀에 켜고 끄기

    func windowsDir(_ name: String, prefix: URL) -> URL {
        prefix.appendingPathComponent("drive_c/windows/\(name)", isDirectory: true)
    }

    func backupDir(_ name: String, prefix: URL) -> URL {
        prefix.appendingPathComponent("\(Self.backupDirName)/\(name)", isDirectory: true)
    }

    /// 보틀의 OpenGL을 Mesa(zink)로. zink가 쓸 KosmicKrisp가 없으면 함께 받는다. 저장한 설정을 돌려준다
    @discardableResult
    public func enable(bottle name: String, events: @escaping @Sendable (RendererEvent) -> Void = { _ in }) throws -> BottleConfig {
        let store = BottleStore(paths: paths)
        var config = try store.load(name)
        let prefix = paths.prefixDir(name)
        guard FileOps.isDirectory(windowsDir("system32", prefix: prefix)) else {
            throw TequilaError.environment("보틀 \(name)의 prefix가 초기화되지 않았습니다 — `tequila reset \(name)`")
        }
        let component = try ensure(events: events)
        if config.kosmicKrispVersion == nil && KosmicKrispManager.newestInstalled(paths: paths) == nil {
            _ = try KosmicKrispManager(paths: paths, runner: runner, github: github).ensure(events: events)
        }
        try copy(component, into: prefix, events: events)
        config.mesaVersion = component.version
        try store.save(config)
        return config
    }

    /// Mesa를 빼고 Wine의 OpenGL로 되돌린다
    @discardableResult
    public func disable(bottle name: String, events: @escaping @Sendable (RendererEvent) -> Void = { _ in }) throws -> BottleConfig {
        let store = BottleStore(paths: paths)
        var config = try store.load(name)
        try restore(prefix: paths.prefixDir(name), events: events)
        config.mesaVersion = nil
        try store.save(config)
        return config
    }

    func copy(_ component: MesaComponent, into prefix: URL, events: @Sendable (RendererEvent) -> Void) throws {
        let fm = FileManager.default
        for slot in MesaComponent.slots {
            let targetDir = windowsDir(slot.windowsDir, prefix: prefix)
            // 32비트 디렉터리가 없는 prefix(64비트 전용)는 건너뛴다
            guard FileOps.isDirectory(targetDir) else { continue }
            let backup = backupDir(slot.windowsDir, prefix: prefix)
            for file in MesaComponent.files {
                let source = paths.mesaDir(component.version).appendingPathComponent("\(slot.archDir)/\(file)")
                let target = targetDir.appendingPathComponent(file)
                // 처음 원본만 백업한다. 원본이 없던 파일은 표시만 남긴다 (DXVK와 같은 방식)
                let saved = backup.appendingPathComponent(file)
                let absent = backup.appendingPathComponent(file + ".absent")
                if !FileOps.exists(saved) && !FileOps.exists(absent) {
                    try fm.createDirectory(at: backup, withIntermediateDirectories: true)
                    if FileOps.exists(target) {
                        try fm.copyItem(at: target, to: saved)
                        events(.backedUp("\(slot.windowsDir)/\(file)"))
                    } else {
                        try Data().write(to: absent)
                    }
                }
                try Self.replace(target, with: source)
                events(.copied("\(slot.windowsDir)/\(file)"))
            }
        }
    }

    func restore(prefix: URL, events: @Sendable (RendererEvent) -> Void) throws {
        let fm = FileManager.default
        for slot in MesaComponent.slots {
            let backup = backupDir(slot.windowsDir, prefix: prefix)
            let targetDir = windowsDir(slot.windowsDir, prefix: prefix)
            for file in MesaComponent.files {
                let target = targetDir.appendingPathComponent(file)
                let saved = backup.appendingPathComponent(file)
                let absent = backup.appendingPathComponent(file + ".absent")
                if FileOps.exists(saved) {
                    try Self.replace(target, with: saved)
                    try fm.removeItem(at: saved)
                    events(.restored("\(slot.windowsDir)/\(file)"))
                } else if FileOps.exists(absent) {
                    if FileOps.exists(target) { try fm.removeItem(at: target) }
                    try fm.removeItem(at: absent)
                    events(.restored("\(slot.windowsDir)/\(file) (원래 없던 파일이라 뺌)"))
                }
            }
        }
    }

    /// target을 source의 복사본으로 바꾼다 (원자적 교체)
    static func replace(_ target: URL, with source: URL) throws {
        let fm = FileManager.default
        let temp = target.deletingLastPathComponent().appendingPathComponent(".\(target.lastPathComponent).tequila-tmp")
        FileOps.removeTemporary(temp)
        try fm.copyItem(at: source, to: temp)
        if FileOps.exists(target) {
            _ = try fm.replaceItemAt(target, withItemAt: temp)
        } else {
            try fm.moveItem(at: temp, to: target)
        }
    }
}
