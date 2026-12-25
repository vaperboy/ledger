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
            choice("Season Pass", "Gold waits on some steps", identifier: "free-gold-pass", action: openPass)
            choice("Goals", "Daily reward and missions. Mission gold has a daily and weekly limit", identifier: "free-gold-missions", action: openLevels)
            choice("Level up", "Many levels pay gold", identifier: "free-gold-levels", action: openLevels)
            choice("Friends' weekly race", "The best three win gold", identifier: "free-gold-friends", action: openFriends)
            supporter
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var adChoice: some View {
        let terms: ServerStoreInfo.AdTerms? = session.adTerms
        let gold: Int = terms?.gold ?? terms?.baseGold ?? 1
        let wait: Int = (session.isSupporter ? (terms?.supporterCooldown ?? 180) : (terms?.baseCooldown ?? 300)) / 60
        let left: Int = terms?.left ?? terms?.perDay ?? 10
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("\(wait) minutes between ads.").storeText(.note, MBStoreTone.soft)
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Watch a short ad").storeText(.name, MBStoreTone.goldInk)
                    Text("\(StoreText.gold(gold)) each, \(left) left today").storeText(.note, MBStoreTone.goldInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                AdGoldBubble(listed: true)
            }
            .padding(MB.Space.m)
            .storeTile(fill: MBStoreTone.gold, radius: MBStoreTone.tileRadius)
        }
    }

    private func words(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).storeText(.name)
            Text(note).storeText(.note, MBStoreTone.soft)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choice(_ title: String, _ note: String, identifier: String, action: @escaping () -> Void) -> some View {
        StoreRowLink(title: title, note: note, identifier: identifier, action: action)
    }

    private var supporter: some View {
        let terms: ServerStoreInfo.AdTerms? = session.adTerms
        let ads: Int = terms?.supporterAds ?? 50
        let base: Int = terms?.baseGold ?? 1
        let plus: Int = terms?.supporterGold ?? base
        let extra: String = plus > base ? "a badge, \(StoreText.gold(plus)) per ad and a shorter wait" : "a badge and a shorter wait"
        let watched: Int = min(terms?.watched ?? 0, ads)
        let figures: [String] = [StoreText.gold(plus) + " per ad", "\((terms?.supporterCooldown ?? 180) / 60) min between ads", "A badge"]
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(session.isSupporter ? "Your Supporter perks" : "Become a Supporter").storeText(.section).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.m) { ForEach(figures, id: \.self) { Text($0).storeText(.name, MBStoreTone.gold).fixedSize() } }
                VStack(alignment: .leading, spacing: MB.Space.xxs) { ForEach(figures, id: \.self) { Text($0).storeText(.name, MBStoreTone.gold) } }
            }
            HStack(spacing: MB.Space.s) {
                SupporterMark()
                if session.isSupporter {
                    Text("You are a Supporter").storeText(.name)
                } else if terms != nil {
                    Text("\(watched) of \(ads) ads").storeText(.name).monospacedDigit()
                }
            }
            if !session.isSupporter && terms != nil {
                MBProgressBar(fraction: Double(watched) / Double(max(1, ads)), tint: MBStoreTone.gold, height: 6)
            }
            Text("Buy anything with real money, or watch \(ads) ads, to be a Supporter for good: \(extra). No edge in the game.")
                .storeText(.note, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.m)
        .storeTile(radius: MBStoreTone.tileRadius)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("store-supporter-rules")
    }
}
