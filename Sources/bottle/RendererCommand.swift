import ArgumentParser
import BottleKit
import Foundation

struct RendererCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "renderer",
        abstract: "렌더러 전환 (wined3d, dxvk)"
    )

    @Argument(help: "보틀 이름")
    var name: String

    @Argument(help: "렌더러 (wined3d, dxvk)")
    var renderer: Renderer

    func run() throws {
        let ctx = AppContext.make()
        try Self.switchRenderer(ctx: ctx, bottle: name, to: renderer, dxvkVersion: nil, restore: false)
    }

    static func switchRenderer(ctx: AppContext, bottle: String, to renderer: Renderer, dxvkVersion: String?, restore: Bool, forceCopy: Bool = false) throws {
        throw BottleError.user("렌더러 전환은 아직 구현되지 않았습니다")
    }
}
