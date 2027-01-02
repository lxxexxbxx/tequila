import Foundation

/// 맥용 NW.js 설치와 위치. https://nwjs.io 공식 빌드(normal)를 받아 SHASUMS256.txt로 확인함
///
/// RPG Maker MV/MZ 게임은 윈도우 버전에 32비트 NW.js(0.29 등)가 들어 있어 Wine(WoW64)에서 시작하자마자 죽음
/// 게임 본체는 HTML5라서 맥용 NW.js로 게임 폴더를 바로 열면 Wine 없이 돌아감
public struct NWJSManager: Sendable {
    public static let versionsURL = URL(string: "https://nwjs.io/versions.json")!
    static func baseURL(_ version: String) -> URL { URL(string: "https://dl.nwjs.io/v\(version)/")! }

    let paths: Paths
    let runner: any ProcessRunner
    let fetch: @Sendable (URL) throws -> Data
    let download: @Sendable (URL, URL) throws -> Void

    public init(
        paths: Paths, runner: any ProcessRunner,
        fetch: @escaping @Sendable (URL) throws -> Data = NWJSManager.fetchData,
        download: @escaping @Sendable (URL, URL) throws -> Void = { try Downloader.download(from: $0, to: $1) { _, _ in } }
    ) {
        self.paths = paths
        self.runner = runner
        self.fetch = fetch
        self.download = download
    }

    public static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x64"
        #endif
    }

    public static func archiveName(_ version: String) -> String { "nwjs-v\(version)-osx-\(architecture).zip" }

    /// 설치된 버전 (새것부터)
    public func installedVersions() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: paths.nwjsRoot.path)) ?? []
        return names
            .filter { FileOps.exists(executable(in: paths.nwjsDir($0))) }
            .sorted { Self.compare($0, $1) == .orderedDescending }
    }

    func executable(in dir: URL) -> URL { dir.appendingPathComponent("nwjs.app/Contents/MacOS/nwjs") }

    /// 실행할 nwjs 바이너리. version이 nil이면 가장 새 버전
    public func executable(version: String? = nil) -> URL? {
        guard let v = version ?? installedVersions().first else { return nil }
        let url = executable(in: paths.nwjsDir(v))
        return FileOps.exists(url) ? url : nil
    }

    /// nwjs.io의 현재 안정 버전 (v 없이)
    public func latestStable() throws -> String {
        let data = try fetch(Self.versionsURL)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let stable = json["stable"] as? String else {
            throw TequilaError.environment(L("NW.js 버전 목록을 읽지 못했습니다: \(Self.versionsURL.absoluteString)"))
        }
        return stable.hasPrefix("v") ? String(stable.dropFirst()) : stable
    }

    /// 받아서 확인하고 components/nwjs/<버전>/nwjs.app에 둠. 이미 있으면 그대로. 설치한 버전을 돌려줌
    @discardableResult
    public func install(version: String?, log: @Sendable (String) -> Void = { _ in }) throws -> String {
        let v = try version.map { $0.hasPrefix("v") ? String($0.dropFirst()) : $0 } ?? latestStable()
        if executable(version: v) != nil {
            log(L("NW.js \(v)은(는) 이미 설치되어 있습니다"))
            return v
        }
        let name = Self.archiveName(v)
        let sums = String(decoding: try fetch(Self.baseURL(v).appendingPathComponent("SHASUMS256.txt")), as: UTF8.self)
        guard let expected = Self.checksum(for: name, in: sums) else {
            throw TequilaError.environment(L("NW.js \(v)에 맥(\(Self.architecture))용 파일이 없습니다: \(name)"))
        }
        let archive = paths.downloadsDir.appendingPathComponent(name)
        log(L("내려받는 중: \(Self.baseURL(v).appendingPathComponent(name).absoluteString)"))
        try download(Self.baseURL(v).appendingPathComponent(name), archive)
        defer { FileOps.removeTemporary(archive) }
        let actual = try FileOps.sha256(of: archive)
        guard actual == expected else {
            throw TequilaError.environment(L("NW.js 체크섬이 맞지 않습니다 (\(name)): \(actual) ≠ \(expected)"))
        }

        let tmp = try paths.makeTemporaryDirectory(prefix: "nwjs")
        defer { FileOps.removeTemporary(tmp) }
        // 앱 번들의 심볼릭 링크와 권한을 그대로 풀도록 ditto를 씀
        let result = try runner.run(ProcessRequest(executable: "/usr/bin/ditto", arguments: ["-x", "-k", archive.path, tmp.path]))
        guard result.succeeded else {
            throw TequilaError.environment(L("NW.js 압축 해제 실패: \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))"))
        }
        guard let app = Extractor.findItems(withExtension: "app", in: tmp, maxDepth: 2).first(where: { $0.lastPathComponent == "nwjs.app" }) else {
            throw TequilaError.environment(L("내려받은 NW.js에 nwjs.app이 없습니다"))
        }
        let dest = paths.nwjsDir(v)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: app, to: dest.appendingPathComponent("nwjs.app"))
        log(L("NW.js \(v) 설치: \(dest.path)"))
        return v
    }

    static func checksum(for file: String, in sums: String) -> String? {
        for line in sums.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            if parts.count >= 2, parts.last.map({ $0.hasPrefix("*") ? String($0.dropFirst()) : String($0) }) == file {
                return parts[0].lowercased()
            }
        }
        return nil
    }

    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    public static func fetchData(_ url: URL) throws -> Data {
        let box = ResultBox<Data>()
        let done = DispatchSemaphore(value: 0)
        var request = URLRequest(url: url)
        request.setValue("tequila-cli", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                box.set(.failure(TequilaError.environment(L("네트워크 오류: \(error.localizedDescription)"))))
            } else if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                box.set(.failure(TequilaError.environment("HTTP \(http.statusCode): \(url.absoluteString)")))
            } else {
                box.set(.success(data ?? Data()))
            }
            done.signal()
        }.resume()
        done.wait()
        return try box.get()
    }
}

/// NW.js 게임 폴더 다루기
public enum NWJSApp {
    /// exe 옆에 nw.dll과 package.json이 있으면 NW.js 게임 폴더 (RPG Maker MV/MZ 등)
    public static func appDirectory(forExe exe: String) -> URL? {
        guard exe.hasPrefix("/") else { return nil }
        let dir = URL(fileURLWithPath: exe).deletingLastPathComponent()
        guard FileOps.exists(dir.appendingPathComponent("package.json")), FileOps.exists(dir.appendingPathComponent("nw.dll")) else { return nil }
        return dir
    }

    /// NW.js에 넘길 폴더. package.json의 name이 비어 있으면 새 NW.js가 거부하므로
    /// workDir/app에 name을 채운 package.json과 게임 파일 링크로 래퍼를 만듦 (게임 폴더는 건드리지 않음).
    public static func runDirectory(appDir: URL, id: String, workDir: URL) throws -> URL {
        let manifestURL = appDir.appendingPathComponent("package.json")
        let data = try Data(contentsOf: manifestURL)
        guard var manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TequilaError.user(L("package.json을 읽지 못했습니다: \(manifestURL.path)"))
        }
        let name = (manifest["name"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        let wrapper = workDir.appendingPathComponent("app", isDirectory: true)
        guard name.isEmpty else {
            FileOps.removeTemporary(wrapper)
            return appDir
        }
        // RPG Maker는 세이브를 index.html 옆 save/에 씀. 래퍼에 실제 폴더가 생기지 않게 게임 폴더에 먼저 만들어 링크함
        let main = manifest["main"] as? String ?? "index.html"
        if !main.contains("://"), (main as NSString).deletingLastPathComponent.isEmpty {
            try FileManager.default.createDirectory(at: appDir.appendingPathComponent("save", isDirectory: true), withIntermediateDirectories: true)
        }
        FileOps.removeTemporary(wrapper)
        try FileManager.default.createDirectory(at: wrapper, withIntermediateDirectories: true)
        for item in try FileManager.default.contentsOfDirectory(atPath: appDir.path) where item != "package.json" && item != ".DS_Store" {
            try FileManager.default.createSymbolicLink(at: wrapper.appendingPathComponent(item), withDestinationURL: appDir.appendingPathComponent(item))
        }
        manifest["name"] = id
        let out = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try out.write(to: wrapper.appendingPathComponent("package.json"))
        return wrapper
    }
}
