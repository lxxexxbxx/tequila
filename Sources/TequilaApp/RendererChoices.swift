import SwiftUI
import TequilaKit

extension Renderer {
    var displayName: String {
        switch self {
        case .wined3d: return "wined3d"
        case .dxvk: return "DXVK"
        case .d3dmetal: return "D3DMetal"
        }
    }

    /// 선택 목록에 보일 설명
    var choiceLabel: String {
        switch self {
        case .wined3d: return L("wined3d: DX9 이하, 2D 게임")
        case .dxvk: return L("DXVK: DX10/11 (Unity, Unreal 등)")
        case .d3dmetal: return L("D3DMetal: DX11/12 (애플 GPTK)")
        }
    }

    /// 이 런타임에서 고를 수 있는 렌더러. gptk는 D3DMetal만 (MoltenVK가 없어 DXVK가 안 되고, 내장 d3d11이 곧 D3DMetal),
    /// 그 밖에는 wined3d·DXVK. 지금 값이 목록에 없으면 뒤에 붙여 그대로 보이게 함
    static func choices(for flavor: WineFlavor?, current: Renderer? = nil) -> [Renderer] {
        var list: [Renderer] = flavor?.hasD3DMetal == true ? [.d3dmetal] : [.wined3d, .dxvk]
        if let current, !list.contains(current) { list.append(current) }
        return list
    }
}
