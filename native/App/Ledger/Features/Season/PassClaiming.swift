import SwiftUI
import Simulation

@MainActor
enum PassClaiming {
    static func claim(_ tier: Int, _ track: SeasonPass.Track, premium: Bool, store: GameStore) -> ClaimMomentContent? {
        switch SeasonModel.shared.claim(track, tier: tier, isPlus: premium) {
        case .claimed(let r):
            store.payOwedXP()
            chime()
            if let line = wearLine(r) { post(line, tone: .good, link: .customise, store: store) }
            return ClaimMomentContent(item: Unlockable(r), title: r.title, more: 0)
        case .noReward:
            refuse(store: store)
            return nil
        default:
            return nil
        }
    }

    static func claimAll(premium: Bool, store: GameStore) -> ClaimMomentContent? {
        let got: [SeasonReward] = SeasonModel.shared.claimAll(isPlus: premium)
        guard !got.isEmpty else { refuse(store: store); return nil }
        store.payOwedXP()
        chime()
        let worn: [SeasonReward] = got.filter { wearLine($0) != nil }
        if worn.count == 1, let line = wearLine(worn[0]) { post(line, tone: .good, link: .customise, store: store) }
        else if worn.count > 1 { post("\(worn.count) new items are in your wardrobe.", tone: .good, link: .customise, store: store) }
        return ClaimMomentContent(item: Unlockable(got[0]), title: got[0].title, more: got.count - 1)
    }

    static func claimBonus(premium: Bool, store: GameStore) {
        guard let prize = SeasonModel.shared.claimBonus(premium: premium) else { refuse(store: store); return }
        chime()
        post("Bonus claimed: " + BonusTrackSummary.text(prize) + ".", tone: .good, link: nil, store: store)
    }

    static func post(_ title: String, tone: MBEvent.Tone, link: NavRoute?, store: GameStore) {
        store.events.post(MBEvent(level: .toast, family: .reward, title: title, text: "", feel: nil, sound: nil, link: link, tone: tone))
    }

    private static func chime() {
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
    }

    private static func wearLine(_ r: SeasonReward) -> String? {
        switch r.kind {
        case .outfit, .face, .hair, .skin, .bankCard, .screenBackground: return "\(r.title) is in your wardrobe."
        default: return nil
        }
    }

    private static func refuse(store: GameStore) {
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
        post(StoreSession.shared.canSpend ? "Nothing to claim here yet." : "Claims need a connection. Try again when you are online.", tone: .warn, link: nil, store: store)
    }
}
