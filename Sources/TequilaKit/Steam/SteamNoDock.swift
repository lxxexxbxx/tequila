import Foundation

/// Windows 화면에 보이는 Steam을 Dock 아이콘 없이 켠다.
///
/// winemac은 창을 띄우는 Wine 프로세스를 Dock에 올리는데, 다른 프로세스의 Dock 아이콘을 맥 API로 뺄 방법이 없다.
/// 그래서 Steam을 켤 때 작은 라이브러리(support/nodock/nodock.m)를 `DYLD_INSERT_LIBRARIES`로 끼워 넣어
/// Steam 프로세스가 스스로 액세서리 앱(Dock·⌘Tab에 없음)이 되게 한다. Wine 실행 파일은 ad-hoc 서명(hardened runtime 아님)이라 받아들인다.
/// Steam이 켜는 게임은 환경을 물려받지만, 라이브러리가 `\steamapps\` 아래 명령 줄을 보고 건드리지 않는다
public enum SteamNoDock {
    public static let fileName = "libtequila-nodock.dylib"
    public static let variable = "DYLD_INSERT_LIBRARIES"

    /// 앱이 켜질 때 번들에서 복사해 두는 곳 (CLI로 켠 Steam도 쓰게)
    public static func library(paths: Paths) -> URL {
        paths.componentsDir.appendingPathComponent("nodock", isDirectory: true).appendingPathComponent(fileName)
    }

    /// 이 실행에 더할 환경 변수: Windows 화면에 보이도록(`-cef-enable-debugging`) 켜는 Steam이고 라이브러리가 있을 때만
    public static func environment(for game: GameProfile, paths: Paths) -> [String: String] {
        guard SteamClient.isSteamExe(game.exe), SteamViewer.isEnabled(game) else { return [:] }
        let library = library(paths: paths)
        guard FileOps.exists(library) else { return [:] }
        return [variable: library.path]
    }

    /// 앱 번들의 라이브러리를 데이터 폴더로 복사한다. 내용이 같으면 그대로 둔다. 복사했으면 true
    @discardableResult
    public static func install(from bundled: URL, paths: Paths) throws -> Bool {
        let target = library(paths: paths)
        let data = try Data(contentsOf: bundled)
        if let existing = try? Data(contentsOf: target), existing == data { return false }
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        // 돌고 있는 Steam이 쓰는 파일을 덮어쓰지 않게 새 파일로 바꿔 넣는다
        let temporary = target.deletingLastPathComponent().appendingPathComponent(".\(fileName).new")
        try data.write(to: temporary)
        _ = try FileManager.default.replaceItemAt(target, withItemAt: temporary)
        return true
    }
}
