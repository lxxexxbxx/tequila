import Foundation
import TequilaKit

/// 새 버전 확인: 앱을 켤 때 하루 한 번 저절로, 메뉴에서는 언제든
extension Library {
    private static let lastCheckKey = "lastUpdateCheck"

    /// 앱이 켤 때 부름. 인터넷이 없거나 확인하지 못하면 조용히 넘어감
    func checkForUpdateDaily() async {
        let last = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date
        guard AppUpdate.isDue(last: last) else { return }
        await checkForUpdate(asked: false)
    }

    /// `asked`: 사용자가 메뉴에서 고름. 새 버전이 없거나 확인하지 못한 것도 알림
    func checkForUpdate(asked: Bool) async {
        guard let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            if asked { errorMessage = L("앱의 버전 번호를 알 수 없어 새 버전을 확인하지 못했습니다") }
            return
        }
        do {
            let update = try await Task.detached { try AppUpdate.check(current: current) }.value
            UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
            if let update {
                notices.removeAll { $0.link != nil }
                notify(DesktopNotice(title: L("새 버전이 나왔습니다"), text: L("Tequila \(update.version) (지금 쓰는 버전 \(current))"), link: update.page))
            } else if asked {
                notify(DesktopNotice(title: "Tequila", text: L("최신 버전입니다 (\(current))")))
            }
        } catch {
            if asked { errorMessage = L("새 버전을 확인하지 못했습니다. 인터넷 연결을 확인하고 다시 해 보세요.\n\((error as? TequilaError)?.message ?? error.localizedDescription)") }
        }
    }
}
