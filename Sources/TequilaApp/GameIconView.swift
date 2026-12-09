import AppKit
import SwiftUI
import TequilaKit

/// 게임 아이콘. exe 리소스나 NW.js 아이콘을 백그라운드에서 꺼내(GameIconStore 캐시) 보여 주고,
/// 없거나 읽는 중이면 둥근 사각형 안의 게임 컨트롤러 기호를 보여 준다.
/// Library가 environment에 있어야 한다 (데이터 경로를 거기서 얻는다).
struct GameIconView: View {
    @Environment(Library.self) private var library
    let game: GameProfile
    var size: CGFloat = 28

    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        // exe나 실행 방식이 바뀌면 다시 읽는다
        .task(id: LoadKey(id: game.id, exe: game.exe, bottle: game.bottle, launcher: game.launcher)) {
            image = await Self.load(game, paths: library.paths).flatMap(NSImage.init(data:))
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(Color.secondary.opacity(0.15))
            .overlay {
                Image(systemName: "gamecontroller")
                    .font(.system(size: size * 0.5))
                    .foregroundStyle(.secondary)
            }
    }

    private struct LoadKey: Hashable {
        let id: String
        let exe: String
        let bottle: String
        let launcher: GameLauncher
    }

    /// 캐시 확인·exe 읽기·PNG 변환은 메인 스레드 밖에서. PNG 바이트만 넘겨받는다
    static func load(_ game: GameProfile, paths: Paths) async -> Data? {
        await Task.detached(priority: .utility) {
            guard let url = GameIconStore(paths: paths).iconPNG(for: game) else { return nil }
            return try? Data(contentsOf: url)
        }.value
    }
}
