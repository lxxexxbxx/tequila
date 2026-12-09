import Foundation

/// 실행 파일 폴더에 든 MSVC 런타임 DLL.
///
/// Wine은 앱이 자기 폴더에 넣어 둔 `vcruntime140.dll` 등이 있어도 내장(builtin) 런타임을 먼저 쓴다.
/// 내장 ucrtbase는 중첩 C++ 예외 재던지기(“collided unwind”)에서 죽어, STOVE 설치 도우미(LauncherSetup.exe)가
/// `ucrtbase.dll+00025b73`에서 꺼졌다 (docs/NOTES.md STOVE 절). 앱의 런타임을 쓰게 하면(`n,b`) 넘어간다.
/// `n,b`는 앱 폴더에 파일이 없으면 내장으로 돌아가므로, 이 값이 자식 프로세스로 이어져도 해가 없다
public enum AppLocalRuntime {
    /// 앱 폴더에 있으면 native를 먼저 쓰게 할 DLL (확장자 없음, 소문자)
    public static let dllNames: [String] = [
        "concrt140", "msvcp140", "msvcp140_1", "msvcp140_2", "msvcp140_atomic_wait", "msvcp140_codecvt_ids",
        "vccorlib140", "vcruntime140", "vcruntime140_1",
    ]

    /// 폴더에 있는 MSVC 런타임 DLL을 `n,b`로. 폴더를 못 읽으면 빈 값
    public static func overrides(inDirectory directory: URL) -> [String: String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [:] }
        let wanted = Set(dllNames)
        var result: [String: String] = [:]
        for name in names where name.lowercased().hasSuffix(".dll") {
            let key = DllOverrides.normalize(name)
            if wanted.contains(key) { result[key] = "n,b" }
        }
        return result
    }

    /// 실행 파일이 있는 macOS 폴더. macOS 경로면 그 폴더, `C:\`로 시작하는 Windows 경로면 prefix의 drive_c 아래
    public static func directory(of target: ExecutableTarget, prefix: URL) -> URL? {
        if let dir = target.macDirectory { return URL(fileURLWithPath: dir, isDirectory: true) }
        guard let windows = target.windowsDirectory, windows.count >= 2,
              windows.prefix(2).caseInsensitiveCompare("C:") == .orderedSame else { return nil }
        let rest = windows.dropFirst(2).replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/").map(String.init)
        return rest.reduce(prefix.appendingPathComponent("drive_c", isDirectory: true)) {
            $0.appendingPathComponent($1, isDirectory: true)
        }
    }
}
