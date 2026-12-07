import Foundation

/// 렌더러가 요구하는 DLL 오버라이드 (환경변수 합성 4단계).
public enum RendererOverrides {
    /// - wined3d: rendererDlls(예전에 DXVK로 바꾼 DLL)를 모두 builtin(`b`)으로
    /// - dxvk: rendererDlls를 모두 native 우선(`n,b`)으로
    /// - d3dmetal: wined3d와 같다 (gptk 런타임의 내장 d3d11/d3d12/dxgi가 D3DMetal)
    public static func overrides(for config: BottleConfig) -> [String: String] {
        let dlls = config.rendererDlls ?? []
        let mode: String
        switch config.renderer {
        case .wined3d, .d3dmetal: mode = "b"
        case .dxvk: mode = "n,b"
        }
        var result: [String: String] = [:]
        for dll in dlls {
            result[DllOverrides.normalize(dll)] = mode
        }
        return result
    }

    /// 렌더러가 넣는 환경변수 (보틀·게임 env가 덮어쓸 수 있다).
    /// - d3dmetal: `ROSETTA_ADVERTISE_AVX=1` — Rosetta가 AVX를 알리게 해 AVX가 있어야 시작하는 게임을 돌린다 (GPTK 안내와 같음)
    public static func environment(for config: BottleConfig) -> [String: String] {
        config.renderer == .d3dmetal ? ["ROSETTA_ADVERTISE_AVX": "1"] : [:]
    }
}
