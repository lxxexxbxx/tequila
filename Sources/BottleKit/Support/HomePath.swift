import Foundation

/// 홈 기준 경로(~/...) 변환. 기기마다 사용자명이 달라도 같은 설정을 쓰기 위해서다.
public enum HomePath {
    /// 홈 아래 macOS 절대 경로를 ~/... 로 바꾼다. Windows 경로나 홈 밖 경로는 그대로 둔다.
    public static func abbreviate(_ path: String, home: String) -> String {
        guard path.hasPrefix("/") else { return path }
        let h = home.hasSuffix("/") ? String(home.dropLast()) : home
        if path == h { return "~" }
        if path.hasPrefix(h + "/") { return "~" + path.dropFirst(h.count) }
        return path
    }

    /// ~ 또는 ~/... 를 홈 경로로 펼친다. 그 밖의 값은 그대로 둔다.
    public static func expand(_ path: String, home: String) -> String {
        let h = home.hasSuffix("/") ? String(home.dropLast()) : home
        if path == "~" { return h }
        if path.hasPrefix("~/") { return h + path.dropFirst(1) }
        return path
    }
}
