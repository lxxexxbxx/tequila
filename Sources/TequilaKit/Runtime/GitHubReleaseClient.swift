import Foundation

public struct GitHubAsset: Codable, Equatable, Sendable {
    public var name: String
    public var size: Int64
    public var browserDownloadURL: String
    /// "sha256:<hex>" 형식. 오래된 asset에는 없음
    public var digest: String?

    enum CodingKeys: String, CodingKey {
        case name, size, digest
        case browserDownloadURL = "browser_download_url"
    }

    public init(name: String, size: Int64, browserDownloadURL: String, digest: String? = nil) {
        self.name = name
        self.size = size
        self.browserDownloadURL = browserDownloadURL
        self.digest = digest
    }

    /// digest가 sha256이면 16진수 값.
    public var sha256: String? {
        guard let digest, digest.hasPrefix("sha256:") else { return nil }
        return String(digest.dropFirst("sha256:".count)).lowercased()
    }
}

public struct GitHubRelease: Codable, Equatable, Sendable {
    public var tagName: String
    public var name: String?
    public var draft: Bool
    public var prerelease: Bool
    public var publishedAt: String?
    public var assets: [GitHubAsset]

    enum CodingKeys: String, CodingKey {
        case name, draft, prerelease, assets
        case tagName = "tag_name"
        case publishedAt = "published_at"
    }

    public init(tagName: String, name: String? = nil, draft: Bool = false, prerelease: Bool = false, publishedAt: String? = nil, assets: [GitHubAsset]) {
        self.tagName = tagName
        self.name = name
        self.draft = draft
        self.prerelease = prerelease
        self.publishedAt = publishedAt
        self.assets = assets
    }

    /// 태그에서 앞의 v를 뗀 버전 문자열. 글자로 시작하는 태그(`Game-Porting-Toolkit-3.0-3`)는 첫 숫자부터
    public var version: String {
        if tagName.hasPrefix("v"), tagName.dropFirst().first?.isNumber == true { return String(tagName.dropFirst()) }
        if let first = tagName.first, first.isLetter, let digit = tagName.firstIndex(where: \.isNumber) {
            return String(tagName[digit...])
        }
        return tagName
    }

    /// 게시일 (yyyy-MM-dd)
    public var publishedDate: String {
        guard let publishedAt else { return "-" }
        return String(publishedAt.prefix(10))
    }
}

/// GitHub REST API 클라이언트. 인증 없이 호출하고, GITHUB_TOKEN이 있으면 붙임
public final class GitHubReleaseClient: Sendable {
    let token: String?
    let apiBase: URL

    public init(environment: [String: String] = ProcessInfo.processInfo.environment, apiBase: URL = URL(string: "https://api.github.com")!) {
        let token = environment["GITHUB_TOKEN"]
        self.token = (token?.isEmpty ?? true) ? nil : token
        self.apiBase = apiBase
    }

    public static func decodeReleases(_ data: Data) throws -> [GitHubRelease] {
        try JSONDecoder().decode([GitHubRelease].self, from: data)
    }

    /// 릴리스 목록 한 페이지 (최신순).
    public func releases(owner: String, repo: String, page: Int = 1, perPage: Int = 100) throws -> [GitHubRelease] {
        var components = URLComponents(url: apiBase.appendingPathComponent("repos/\(owner)/\(repo)/releases"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "per_page", value: "\(perPage)"), URLQueryItem(name: "page", value: "\(page)")]
        var request = URLRequest(url: components.url!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("tequila-cli", forHTTPHeaderField: "User-Agent")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 30

        let (data, response) = try Self.fetch(request)
        switch response.statusCode {
        case 200:
            break
        case 403, 429:
            let hint = token == nil ? L(". 환경변수 GITHUB_TOKEN을 설정하면 한도가 늘어납니다") : ""
            throw TequilaError.environment(L("GitHub API 요청 한도 초과 (HTTP \(response.statusCode))\(hint)"))
        default:
            throw TequilaError.environment(L("GitHub API 오류: HTTP \(response.statusCode) (\(components.url!.absoluteString))"))
        }
        do {
            return try Self.decodeReleases(data)
        } catch {
            throw TequilaError.environment(L("GitHub API 응답을 해석할 수 없습니다: \(error)"))
        }
    }

    /// 조건에 맞는 릴리스를 찾을 때까지 페이지를 넘김
    public func findRelease(owner: String, repo: String, maxPages: Int = 5, where predicate: (GitHubRelease) -> Bool) throws -> (match: GitHubRelease?, seen: [GitHubRelease]) {
        var seen: [GitHubRelease] = []
        for page in 1...maxPages {
            let batch = try releases(owner: owner, repo: repo, page: page)
            seen += batch
            if let match = batch.first(where: predicate) { return (match, seen) }
            if batch.count < 100 { break }
        }
        return (nil, seen)
    }

    private static func fetch(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        let box = ResultBox<(Data, HTTPURLResponse)>()
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                box.set(.failure(TequilaError.environment(L("네트워크 오류: \(error.localizedDescription)"))))
            } else if let data, let http = response as? HTTPURLResponse {
                box.set(.success((data, http)))
            } else {
                box.set(.failure(TequilaError.environment(L("네트워크 오류: 응답 없음"))))
            }
            done.signal()
        }.resume()
        done.wait()
        return try box.get()
    }
}

/// URL에서 파일을 받음. `.part`로 받은 뒤 끝나면 이름을 바꿈
public enum Downloader {
    public static func download(
        from url: URL,
        to destination: URL,
        progress: @escaping @Sendable (_ received: Int64, _ total: Int64) -> Void
    ) throws {
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let part = destination.appendingPathExtension("part")
        FileOps.removeTemporary(part)

        let delegate = DownloadDelegate(destination: part, progress: progress)
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: queue)
        var request = URLRequest(url: url)
        request.setValue("tequila-cli", forHTTPHeaderField: "User-Agent")
        session.downloadTask(with: request).resume()
        delegate.done.wait()
        session.finishTasksAndInvalidate()

        if let error = delegate.failure {
            FileOps.removeTemporary(part)
            throw error
        }
        if FileOps.exists(destination) {
            FileOps.removeTemporary(destination)
        }
        try FileManager.default.moveItem(at: part, to: destination)
    }
}

final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let destination: URL
    let progress: @Sendable (Int64, Int64) -> Void
    let done = DispatchSemaphore(value: 0)
    var failure: Error?

    init(destination: URL, progress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.destination = destination
        self.progress = progress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        progress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            failure = TequilaError.environment(L("다운로드 실패: HTTP \(http.statusCode) (\(downloadTask.originalRequest?.url?.absoluteString ?? ""))"))
            return
        }
        do {
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            failure = TequilaError.environment(L("받은 파일을 옮기지 못했습니다: \(error.localizedDescription)"))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error, failure == nil {
            failure = TequilaError.environment(L("다운로드 실패: \(error.localizedDescription)"))
        }
        done.signal()
    }
}

/// 스레드 사이에 결과 하나를 넘기는 상자.
final class ResultBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<T, Error>?

    func set(_ value: Result<T, Error>) {
        lock.lock()
        result = value
        lock.unlock()
    }

    func get() throws -> T {
        lock.lock()
        defer { lock.unlock() }
        guard let result else { throw TequilaError.environment(L("내부 오류: 결과 없음")) }
        return try result.get()
    }
}
