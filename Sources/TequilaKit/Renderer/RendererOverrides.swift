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
        if config.mesaVersion != nil {
            result.merge(MesaComponent.dllOverrides) { _, new in new }
        }
        return result
    }

    /// 렌더러가 넣는 환경변수 (보틀·게임 env가 덮어쓸 수 있다).
    /// - d3dmetal: `ROSETTA_ADVERTISE_AVX=1` — Rosetta가 AVX를 알리게 해 AVX가 있어야 시작하는 게임을 돌린다 (GPTK 안내와 같음)
    /// - dxvk gplasync판(`3.2-gplasync`): `DXVK_ASYNC=1` — 처음 보는 셰이더를 기다리지 않고 뒤에서 만든다
    /// - dxvk + KosmicKrisp(DXVK 2.x 이후): `VK_DRIVER_FILES`를 KosmicKrisp의 ICD로 — 런타임의 Vulkan 로더가 MoltenVK 대신 이것을 쓴다.
    ///   `paths`가 없으면 넣지 않는다
    /// - Mesa를 켠 보틀(`mesaVersion`): zink 환경변수와, 렌더러가 넣지 않았으면 KosmicKrisp의 `VK_DRIVER_FILES`
    public static func environment(for config: BottleConfig, paths: Paths? = nil) -> [String: String] {
        var env = rendererEnvironment(for: config, paths: paths)
        if config.mesaVersion != nil {
            env.merge(MesaComponent.environment) { _, new in new }
            // zink는 Vulkan 위에서 돈다. MoltenVK는 zink가 요구하는 기능이 모자라 KosmicKrisp를 쓴다
            if env["VK_DRIVER_FILES"] == nil, let paths,
               let version = config.kosmicKrispVersion ?? KosmicKrispManager.newestInstalled(paths: paths) {
                env["VK_DRIVER_FILES"] = paths.kosmicKrispICD(version).path
            }
        }
        return env
    }

    static func rendererEnvironment(for config: BottleConfig, paths: Paths?) -> [String: String] {
        switch config.renderer {
        case .d3dmetal: return ["ROSETTA_ADVERTISE_AVX": "1"]
        case .dxvk:
            var env: [String: String] = [:]
            if let version = config.kosmicKrispVersion, let paths {
                env["VK_DRIVER_FILES"] = paths.kosmicKrispICD(version).path
            } else {
                // MoltenVK 기본 로그 수준(info)은 UE 게임에서 descriptor pool 경고를 초당 수 MB씩 실행 로그에 쏟는다. 오류만 남긴다
                env["MVK_CONFIG_LOG_LEVEL"] = "1"
            }
            // gplasync판은 이 값이 있어야 셰이더를 비동기로 만든다 (기본 꺼짐)
            if let version = config.dxvkVersion, DXVKComponent.isGPLAsync(version) { env["DXVK_ASYNC"] = "1" }
            return env
        case .wined3d: return [:]
        }
    }
}
