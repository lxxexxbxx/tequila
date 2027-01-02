import Foundation

/// 게임을 켤 때 실제로 실행할 것. 앱의 아이콘, 상세 화면의 실행, `tequila play`가 함께 씀
public struct LaunchTarget: Equatable, Sendable {
    /// 게임 자신, Steam에 주소를 넘기는 실행, 또는 클라이언트
    public var profile: GameProfile
    public var extraEnv: [String: String]
    /// Steam이 켜지고 로그인될 때까지 기다린 뒤 실행함
    public var waitsForSteam: Bool
    /// 켠 뒤 사용자가 할 일
    public var notice: String?

    public static func resolve(
        _ game: GameProfile, among games: [GameProfile], extraEnv: [String: String] = [:], paths: Paths, runner: any ProcessRunner
    ) throws -> LaunchTarget {
        // 상태 파일이 깨졌으면 지금까지처럼 exe로 켬 (GameLaunch가 경고함)
        let launch = (try? RecipeStateStore(paths: paths).load())?.games[game.id]?.launch ?? .exe
        switch launch {
        case .exe:
            return LaunchTarget(profile: game, extraEnv: extraEnv, waitsForSteam: SteamClient.needsClient(game, paths: paths))
        case .steam(let appid):
            try refuse(extraEnv, for: game, via: "Steam")
            let steam = SteamClient(bottle: game.bottle, paths: paths, runner: runner)
            return LaunchTarget(profile: steam.openURLProfile("steam://rungameid/\(appid)", among: games), extraEnv: [:], waitsForSteam: true)
        case .client(let id):
            guard let client = ClientApp.known.first(where: { $0.id == id }) else {
                throw TequilaError.user(L("이 버전이 모르는 클라이언트입니다: \(id). 앱을 업데이트하세요"))
            }
            try refuse(extraEnv, for: game, via: client.name)
            return LaunchTarget(
                profile: client.profile(bottle: game.bottle), extraEnv: ClientCapture.environment(for: client, paths: paths),
                waitsForSteam: false, notice: L("\(client.name)에서 게임 시작을 누르세요")
            )
        }
    }

    /// 게임은 Steam이나 클라이언트의 환경을 물려받음. 조용히 버리지 않음
    private static func refuse(_ env: [String: String], for game: GameProfile, via program: String) throws {
        guard !env.isEmpty else { return }
        throw TequilaError.user(L("\(program)에서 켜지는 게임에는 환경변수를 따로 줄 수 없습니다 (\(game.displayTitle)). 보틀 설정을 쓰세요: tequila env \(game.bottle) set 이름=값"))
    }
}
