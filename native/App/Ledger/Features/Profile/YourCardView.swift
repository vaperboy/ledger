import SwiftUI
import GameCore
import Simulation

struct YourCardView: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    private var data: PlayerCardData? {
        guard let e = store.engine else { return nil }
        return PlayerCardData.mine(e, store: store, badges: ProfileBadge.ids(isAdmin: online.isAdmin, isBeta: online.isBetaTester))
    }

    var body: some View {
        MBScroll {
            if let card = data {
                VStack(spacing: MB.Space.m) {
                    PlayerCardFace(data: card, width: 240)
                        .accessibilityIdentifier("your-card")
                    PlayerCardShareRow(data: card)
                    seen(card)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .peoplePage(title: "Your card", header: { PeopleHeader(title: "Your card") },
                    ground: { ProfileGround(worn: data?.worn ?? [:], showsBackdrop: true) })
        .mbPhoneStyle(.profile)
    }

    private func seen(_ card: PlayerCardData) -> some View {
        let rank: Int? = BoardRankMemory.lastRank(.netWorth)
        let worth: String = card.figures.first { (f: PlayerCardFigure) -> Bool in f.title == "Net worth" }?.value ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Where players see it").mbText(.cardTitle, color: MB.ink)
            VStack(spacing: 0) {
                CardSeenRow(data: card, line: rank.map { (r: Int) -> String in "Rank #\(r) in Rankings" } ?? "In Rankings", value: worth)
                CardSeenRow(data: card, line: ProfileWords.line(level: store.engine?.playerLevel.level, title: card.title, country: ""), value: "Friends")
            }
            .padding(.horizontal, MB.Space.m)
            .mbCard()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PlayerCardShareRow: View {
    var data: PlayerCardData

    var body: some View {
        ShareLink(item: PlayerCardShare(data: data), preview: SharePreview(data.name)) {
            Text("Share").frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .accessibilityIdentifier("your-card-share")
    }
}
