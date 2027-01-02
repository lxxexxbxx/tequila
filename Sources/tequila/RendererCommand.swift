import ArgumentParser
import TequilaKit
import Foundation

struct RendererCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "renderer",
        abstract: L("렌더러 전환 (wined3d, dxvk, d3dmetal)"),
        discussion: L("""
        dxvk: DXVK-macOS DLL을 prefix에 복사하고 n,b로 오버라이드 (원본은 prefix/.bottle-backup에 백업)
        wined3d: 오버라이드만 b로 바꿈. --restore를 주면 백업한 원본 DLL도 되돌림
        d3dmetal: gptk 런타임 보틀 전용. 내장 d3d11/d3d12/dxgi(= D3DMetal)를 쓰도록 b로 바꾸고 ROSETTA_ADVERTISE_AVX=1을 넣음
        """)
    )

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("렌더러 (wined3d, dxvk, d3dmetal)")))
    var renderer: Renderer

    @Option(help: ArgumentHelp(L("DXVK 버전 (예: 1.10.3-20230507-repack, 3.2). 생략하면 설치된 최신, 없으면 Gcenx/DXVK-macOS 최신. 2.x 이후(Sikarugir-App/dxvk)는 Vulkan 드라이버 KosmicKrisp도 받아 씀. `3.2-gplasync`처럼 쓰면 비동기 셰이더 컴파일 버전을 받고 DXVK_ASYNC=1을 켬")))
    var dxvkVersion: String?

    @Flag(help: ArgumentHelp(L("wined3d로 되돌릴 때 백업한 원본 DLL도 복원")))
    var restore = false

    func validate() throws {
        if restore && renderer == .dxvk { throw ValidationError(L("--restore는 wined3d·d3dmetal과 함께만 쓸 수 있습니다")) }
        if dxvkVersion != nil && renderer != .dxvk { throw ValidationError(L("--dxvk-version은 dxvk와 함께만 쓸 수 있습니다")) }
    }

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        try Self.switchRenderer(ctx: ctx, bottle: name, to: renderer, dxvkVersion: dxvkVersion, restore: restore)
    }

    static func switchRenderer(ctx: AppContext, bottle: String, to renderer: Renderer, dxvkVersion: String?, restore: Bool, forceCopy: Bool = false) throws {
        let manager = RendererManager(paths: ctx.paths, runner: ctx.runner)
        let printer = RendererEventPrinter()
        let config = try manager.switchRenderer(
            bottle: bottle, to: renderer, dxvkVersion: dxvkVersion, restore: restore, forceCopy: forceCopy,
            events: { printer.handle($0) }
        )
        printSummary(config)
    }

    static func printSummary(_ config: BottleConfig) {
        let overrides = RendererOverrides.overrides(for: config)
        let text = overrides.isEmpty ? L("(없음)") : DllOverrides.serialize(overrides)
        Console.print(Console.paint(L("\(config.name): 렌더러 \(config.renderer.rawValue)"), .green) + L("  오버라이드 \(text)"))
    }
}

final class RendererEventPrinter: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPercent = -1

    func handle(_ event: RendererEvent) {
        lock.lock()
        defer { lock.unlock() }
        switch event {
        case .downloading:
            if let fraction = event.fraction {
                let percent = Int(fraction * 100)
                if percent != lastPercent {
                    lastPercent = percent
                    Console.progress(L("다운로드 중 \(percent)%"))
                }
            }
        case .downloaded:
            Console.endProgress()
            Console.print(L("다운로드 완료"))
        default:
            if let message = event.message { Console.print(message) }
        }
    }
}
