import Foundation

/// 여러 단계로 된 보틀 작업 (CLI·GUI 공용): 만들기(+DXVK, 일본어 폰트), prefix 초기화(설정 다시 적용).
public struct BottleOperations: Sendable {
    let paths: Paths
    let runner: any ProcessRunner

    public init(paths: Paths, runner: any ProcessRunner) {
        self.paths = paths
        self.runner = runner
    }

    /// 보틀을 만들고 prefix를 초기화한 뒤, 요청하면 DXVK·D3DMetal로 바꾸고 일본어 폰트 치환을 등록함
    @discardableResult
    public func create(
        name: String, runtime: String?, locale: String?, renderer requested: Renderer?, japaneseFonts: Bool = false,
        log: @escaping @Sendable (String) -> Void = { _ in },
        rendererEvents: @escaping @Sendable (RendererEvent) -> Void = { _ in }
    ) throws -> BottleConfig {
        // 렌더러를 안 정했으면 런타임에 맞춰 (gptk면 d3dmetal). 런타임과 맞지 않으면 만들기 전에 거부함
        let flavor = try RuntimeStore(paths: paths).resolve(runtime).flavor
        let renderer = requested ?? Renderer.preferred(for: flavor)
        guard renderer.isSupported(by: flavor) else {
            throw TequilaError.user(L("D3DMetal은 gptk 런타임에서만 쓸 수 있습니다. --runtime으로 gptk 런타임을 고르세요"))
        }
        var config = try BottleManager(paths: paths, runner: runner).create(
            name: name, runtime: runtime, locale: locale, renderer: .wined3d, progress: log
        )
        log(L("보틀 생성 완료: \(config.name)"))
        if renderer != .wined3d {
            log(renderer == .dxvk ? L("렌더러를 DXVK로 바꿉니다") : L("렌더러를 D3DMetal로 바꿉니다"))
            config = try RendererManager(paths: paths, runner: runner).switchRenderer(bottle: name, to: renderer, events: rendererEvents)
        }
        if japaneseFonts {
            log(L("일본어 폰트 치환 등록"))
            try FontManager(paths: paths, runner: runner).applyJapaneseReplacements(bottle: name)
        }
        return config
    }

    /// prefix만 휴지통으로 보내고 다시 만듦. DXVK·Mesa였으면 DLL을 다시 복사하고, 일본어 폰트 치환이 있었으면 다시 등록함
    public func reset(
        name: String,
        log: @escaping @Sendable (String) -> Void = { _ in },
        rendererEvents: @escaping @Sendable (RendererEvent) -> Void = { _ in }
    ) throws {
        let manager = BottleManager(paths: paths, runner: runner)
        let config = try manager.store.load(name)
        let fonts = FontManager(paths: paths, runner: runner)
        let hadFonts = !((try? fonts.currentReplacements(bottle: name)) ?? [:]).isEmpty
        try manager.reset(name, progress: log)
        if config.renderer == .dxvk {
            log(L("렌더러가 dxvk라 DXVK DLL을 다시 복사합니다"))
            _ = try RendererManager(paths: paths, runner: runner).switchRenderer(
                bottle: name, to: .dxvk, dxvkVersion: config.dxvkVersion, forceCopy: true, events: rendererEvents
            )
        }
        if config.mesaVersion != nil {
            log(L("OpenGL이 Mesa라 Mesa DLL을 다시 넣습니다"))
            _ = try MesaManager(paths: paths, runner: runner).enable(bottle: name, events: rendererEvents)
        }
        if hadFonts {
            log(L("일본어 폰트 치환을 다시 등록합니다"))
            try fonts.applyJapaneseReplacements(bottle: name)
        }
        log(L("초기화 완료: \(name)"))
    }
}

extension RendererEvent {
    /// 사람이 읽을 한 줄. 다운로드 진행(downloading)은 nil: `fraction`을 씀
    public var message: String? {
        switch self {
        case .usingInstalledDXVK(let c): return L("DXVK \(c.version) 사용 (이미 받음)")
        case .selectedDXVK(let tag, let asset): return "DXVK \(tag): \(asset.name) (\(FileOps.formatBytes(asset.size)))"
        case .downloading: return nil
        case .downloaded: return L("다운로드 완료")
        case .verified(let sha, let checked): return checked ? L("sha256 일치: \(sha)") : L("sha256 (API digest 없음, 기록만): \(sha)")
        case .installedDXVK(let c): return L("DXVK \(c.version) 준비 완료: x64 \(c.x64.joined(separator: ", ")) / x32 \(c.x32.joined(separator: ", "))")
        case .foundMoltenVK(let url): return L("MoltenVK: \(url.lastPathComponent) 확인")
        case .selectedKosmicKrisp(let tag, let asset): return "KosmicKrisp \(tag): \(asset.name) (\(FileOps.formatBytes(asset.size)))"
        case .usingKosmicKrisp(let c, let downloaded):
            return L("Vulkan 드라이버: KosmicKrisp \(c.version)\(downloaded ? L(" 설치 완료") : L(" 사용 (이미 받음)"))")
        case .backedUp(let path): return L("  백업 \(path)")
        case .copied(let path): return L("  복사 \(path)")
        case .restored(let path): return L("  복원 \(path)")
        case .overridesOnly: return L("DLL 파일은 그대로 두고 오버라이드만 바꿉니다")
        case .info(let text): return text
        }
    }

    /// 다운로드 진행률 (0...1). 다운로드 이벤트가 아니면 nil
    public var fraction: Double? {
        guard case .downloading(let received, let total) = self, total > 0 else { return nil }
        return Double(received) / Double(total)
    }
}
