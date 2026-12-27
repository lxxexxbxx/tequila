import Foundation

/// 엘든링(DirectX 12)이 KosmicKrisp에서 켜지게 하는 중계 Vulkan 드라이버(support/vkshim/vkshim.c).
///
/// 앱이 켜질 때 번들에서 데이터 폴더(components/vkshim)로 복사한다. 레시피(`RecipeLayer`)의 `VK_DRIVER_FILES`가 여기의 icd.json을,
/// `TEQUILA_VK_DRIVER`가 진짜 드라이버를 가리킬 때만 쓰이므로 다른 게임에는 영향이 없다
public enum VulkanShim {
    public static let fileName = "libtequila-vkshim.dylib"
    public static let manifestName = "icd.json"
    /// 진짜 드라이버의 경로를 알려 주는 환경변수
    public static let driverVariable = "TEQUILA_VK_DRIVER"
    /// 라이브러리 경로는 이 파일을 기준으로 한 상대 경로
    static let manifest = """
    {"file_format_version":"1.0.1","ICD":{"api_version":"1.4.368","library_path":"./\(fileName)"}}

    """

    public static func directory(paths: Paths) -> URL {
        paths.componentsDir.appendingPathComponent("vkshim", isDirectory: true)
    }

    /// 앱 번들의 라이브러리와 icd.json을 데이터 폴더에 둔다. 내용이 같은 파일은 그대로 둔다. 바꾼 것이 있으면 true
    @discardableResult
    public static func install(from bundled: URL, paths: Paths) throws -> Bool {
        let folder = directory(paths: paths)
        let library = try Data(contentsOf: bundled)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var changed = false
        for (name, data) in [(fileName, library), (manifestName, Data(manifest.utf8))] {
            let target = folder.appendingPathComponent(name)
            if let existing = try? Data(contentsOf: target), existing == data { continue }
            // 돌고 있는 게임이 쓰는 파일을 덮어쓰지 않게 새 파일로 바꿔 넣는다
            let temporary = folder.appendingPathComponent(".\(name).new")
            try data.write(to: temporary)
            _ = try FileManager.default.replaceItemAt(target, withItemAt: temporary)
            changed = true
        }
        return changed
    }
}
