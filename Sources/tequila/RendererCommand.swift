import ArgumentParser
import TequilaKit
import Foundation

struct RendererCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "renderer",
        abstract: "렌더러 전환 (wined3d, dxvk)",
        discussion: """
        dxvk: DXVK-macOS DLL을 prefix에 복사하고 n,b로 오버라이드 (원본은 prefix/.bottle-backup에 백업)
        wined3d: 오버라이드만 b로 바꾼다. --restore를 주면 백업한 원본 DLL도 되돌린다
        """
    )

    @Argument(help: "보틀 이름")
    var name: String

    @Argument(help: "렌더러 (wined3d, dxvk)")
    var renderer: Renderer

    @Option(help: "DXVK 버전 (예: 1.10.3-20230507-repack). 생략하면 설치된 최신, 없으면 GitHub 최신")
    var dxvkVersion: String?

    @Flag(help: "wined3d로 되돌릴 때 백업한 원본 DLL도 복원")
    var restore = false

    func validate() throws {
        if restore && renderer != .wined3d { throw ValidationError("--restore는 wined3d와 함께만 쓸 수 있습니다") }
        if dxvkVersion != nil && renderer != .dxvk { throw ValidationError("--dxvk-version은 dxvk와 함께만 쓸 수 있습니다") }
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
        let overrides = RendererOverrides.overrides(for: config)
        let text = overrides.isEmpty ? "(없음)" : DllOverrides.serialize(overrides)
        Console.print(Console.paint("\(bottle): 렌더러 \(config.renderer.rawValue)", .green) + "  오버라이드 \(text)")
    }
}

final class RendererEventPrinter: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPercent = -1

    func handle(_ event: RendererEvent) {
        lock.lock()
        defer { lock.unlock() }
        switch event {
        case .usingInstalledDXVK(let c):
            Console.print("DXVK \(c.version) 사용 (이미 받음)")
        case .selectedDXVK(let tag, let asset):
            Console.print("DXVK \(tag): \(asset.name) (\(FileOps.formatBytes(asset.size)))")
        case .downloading(let received, let total):
            let percent = total > 0 ? Int(received * 100 / total) : 0
            if percent != lastPercent {
                lastPercent = percent
                Console.progress("다운로드 중 \(percent)%")
            }
        case .downloaded:
            Console.endProgress()
            Console.print("다운로드 완료")
        case .verified(let sha, let checked):
            Console.print(checked ? "sha256 일치: \(sha)" : "sha256 (API digest 없음, 기록만): \(sha)")
        case .installedDXVK(let c):
            Console.print("DXVK \(c.version) 준비 완료: x64 \(c.x64.joined(separator: ", ")) / x32 \(c.x32.joined(separator: ", "))")
        case .foundMoltenVK(let url):
            Console.print("MoltenVK: \(url.lastPathComponent) 확인")
        case .backedUp(let path):
            Console.print("  백업 \(path)")
        case .copied(let path):
            Console.print("  복사 \(path)")
        case .restored(let path):
            Console.print("  복원 \(path)")
        case .overridesOnly:
            Console.print("DLL 파일은 그대로 두고 오버라이드만 바꿉니다")
        }
    }
}
