import SwiftUI
import Simulation

struct StoreFreeGoldSection: View {
    var openPass: () -> Void
    var openLevels: () -> Void
    var openFriends: () -> Void
    private let session = StoreSession.shared

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            adChoice
            choice("Season Pass rewards", "Gold on some steps", identifier: "free-gold-pass", action: openPass)
            choice("Level up", "Many levels pay gold", identifier: "free-gold-levels", action: openLevels)
            choice("Friends' weekly race", "The top three win gold", identifier: "free-gold-friends", action: openFriends)
            line("Daily reward", "Gold on some days of your streak", identifier: "free-gold-daily")
            line("Missions", "Gold on some missions, up to a daily and weekly limit", identifier: "free-gold-missions")
            supporter
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var adChoice: some View {
        let terms: ServerStoreInfo.AdTerms? = session.adTerms
        let gold: Int = terms?.gold ?? terms?.baseGold ?? 1
        let wait: Int = (session.isSupporter ? (terms?.supporterCooldown ?? 180) : (terms?.baseCooldown ?? 300)) / 60
        let perDay: Int = terms?.perDay ?? 10
        return HStack(spacing: MB.Space.s) {
            words("Watch an ad", "\(StoreText.gold(gold)), up to \(perDay) a day, \(wait) minutes apart")
            AdGoldBubble(listed: true)
        }
        .padding(.vertical, MB.Space.xs)
        .frame(minHeight: MB.Space.touch)
    }

    private func words(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).mbText(.name)
            Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ title: String, _ note: String, identifier: String) -> some View {
        words(title, note)
            .frame(minHeight: MB.Space.touch)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
    }

    private func choice(_ title: String, _ note: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); action() } label: {
            HStack(spacing: MB.Space.s) {
                words(title, note)
                MBIconView(.chevron, size: 14, color: MB.inkSoft)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(identifier)
    }

    private var supporter: some View {
        let terms: ServerStoreInfo.AdTerms? = session.adTerms
        let ads: Int = terms?.supporterAds ?? 50
        let base: Int = terms?.baseGold ?? 1
        let plus: Int = terms?.supporterGold ?? base
        let extra: String = plus > base ? "a badge, \(StoreText.gold(plus)) per ad and a shorter wait" : "a badge and a shorter wait"
        let watched: Int = min(terms?.watched ?? 0, ads)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                SupporterMark()
                if session.isSupporter {
                    Text("You are a Supporter").mbText(.name)
                } else if terms != nil {
                    Text("Ads watched \(watched) of \(ads)").mbText(.name).monospacedDigit()
                }
            }
            Text("Buy anything with real money, or watch \(ads) ads, to be a Supporter for good: \(extra). No edge in the game.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, MB.Space.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("store-supporter-rules")
    }
}
