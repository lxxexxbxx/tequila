import Foundation

/// 렌더러가 요구하는 DLL 오버라이드 (환경변수 합성 4단계).
public enum RendererOverrides {
    /// - wined3d: rendererDlls(예전에 DXVK로 바꾼 DLL)를 모두 builtin(`b`)으로
    /// - dxvk: rendererDlls를 모두 native 우선(`n,b`)으로
    public static func overrides(for config: BottleConfig) -> [String: String] {
        let dlls = config.rendererDlls ?? []
        let mode: String
        switch config.renderer {
        case .wined3d: mode = "b"
        case .dxvk: mode = "n,b"
        }
        var result: [String: String] = [:]
        for dll in dlls {
            result[DllOverrides.normalize(dll)] = mode
        }
        return result
    }
}
