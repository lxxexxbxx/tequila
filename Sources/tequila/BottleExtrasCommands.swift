import ArgumentParser
import TequilaKit
import Foundation

struct MesaCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mesa",
        abstract: L("OpenGL을 Mesa(zink → Vulkan)로 돌리기 (on, off, status)"),
        discussion: L("""
        Wine의 macOS OpenGL은 2.1까지라 OpenGL 3.3 이상을 요구하는 게임은 회색 화면 뒤 꺼짐
        on: pal1000/mesa-dist-win의 opengl32.dll·libgallium_wgl.dll을 prefix의 system32·syswow64에 넣고(원본은 백업)
            opengl32=n,b, GALLIUM_DRIVER=zink, MESA_GL_VERSION_OVERRIDE=4.5COMPAT, MESA_GLSL_VERSION_OVERRIDE=450을 씀
            zink가 쓸 Vulkan 드라이버 KosmicKrisp가 없으면 함께 받음
        off: 원본 DLL로 되돌리고 설정을 뺌
        보틀 전체에 적용됨: Wine 내장 Direct3D(wined3d)도 OpenGL을 쓰므로 wined3d 게임도 Mesa를 거침
        """)
    )

    enum Action: String, ExpressibleByArgument, CaseIterable { case on, off, status }

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("동작 (on, off, status)")))
    var action: Action = .status

    func run() throws {
        let ctx = AppContext.make()
        defer { ctx.syncSetup() }
        let manager = MesaManager(paths: ctx.paths, runner: ctx.runner)
        let printer = RendererEventPrinter()
        switch action {
        case .on:
            let config = try manager.enable(bottle: name, events: { printer.handle($0) })
            Console.print(Console.paint("\(name): OpenGL → Mesa \(config.mesaVersion ?? "?") (zink)", .green))
        case .off:
            try manager.disable(bottle: name, events: { printer.handle($0) })
            Console.print(Console.paint(L("\(name): OpenGL → Wine 기본"), .green))
        case .status:
            let config = try BottleStore(paths: ctx.paths).load(name)
            Console.print("\(name): OpenGL \(config.mesaVersion.map { "Mesa \($0) (zink)" } ?? L("Wine 기본"))")
            let installed = manager.installed().map(\.version)
            Console.print(L("받아 둔 Mesa: \(installed.isEmpty ? L("없음") : installed.joined(separator: ", "))"))
        }
    }
}

struct WebView2Command: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "webview2",
        abstract: L("Microsoft Edge WebView2 런타임 설치·확인 (install, status)"),
        discussion: L("""
        STOVE처럼 웹 화면을 쓰는 런처는 WebView2가 없으면 powershell로 설치하려다(Wine에서는 동작하지 않음) 조용히 꺼짐
        install: Microsoft의 부트스트래퍼(MicrosoftEdgeWebview2Setup.exe, 약 2MB)를 받아 보틀에서 /silent /install로 돌림
                 부트스트래퍼가 런타임 본체(수백 MB)를 인터넷에서 더 받음
        """)
    )

    enum Action: String, ExpressibleByArgument, CaseIterable { case install, status }

    @Argument(help: ArgumentHelp(L("보틀 이름")))
    var name: String

    @Argument(help: ArgumentHelp(L("동작 (install, status)")))
    var action: Action = .status

    func run() throws {
        let ctx = AppContext.make()
        let installer = WebView2Installer(paths: ctx.paths, runner: ctx.runner)
        _ = try BottleStore(paths: ctx.paths).load(name)
        switch action {
        case .status:
            Console.print("\(name): WebView2 \(installer.installedVersion(bottle: name) ?? L("없음"))")
        case .install:
            if let version = installer.installedVersion(bottle: name) {
                Console.print(L("\(name): WebView2 \(version)이 이미 있습니다"))
                return
            }
            Console.print(L("WebView2 설치 중… (몇 분 걸릴 수 있습니다)"))
            let version = try installer.install(bottle: name) { received, total in
                if total > 0 { Console.progress(L("부트스트래퍼 받는 중 \(Int(Double(received) / Double(total) * 100))%")) }
            }
            Console.endProgress()
            Console.print(Console.paint(L("\(name): WebView2 \(version) 설치 완료"), .green))
        }
    }
}
