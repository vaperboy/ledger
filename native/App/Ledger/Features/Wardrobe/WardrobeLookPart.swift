import SwiftUI
import Countries
import GameCore
import Simulation

enum AppLookTab: String, CaseIterable, Hashable {
    case background = "Background", card = "Bank card"
}

struct HomeLookPreview: View {
    var backgroundID: String
    var cardID: String
    @Environment(GameStore.self) private var store

    private static let panelTop: CGFloat = 156
    private static let cardFull: CGFloat = 362
    private static let cardShown: CGFloat = 216

    var body: some View {
        let e: GameEngine? = store.engine
        let card = MBGlossCardSummary(label: "Net worth", amount: e?.netWorth.total ?? 0, currency: e?.homeCurrency ?? MBSample.currency,
                                      change: nil, changeShare: nil, changeCaption: "", cash: e?.state.accountBalance ?? 0,
                                      digits: e.map { (g: GameEngine) -> String in HomeSummary.cardDigits(g) } ?? "0000", spoken: "Net worth")
        return ZStack(alignment: .top) {
            LookBackdrop(backgroundID: backgroundID)
            WorthCard(cardID: cardID, summary: card, width: Self.cardFull, openRecords: {}, openBank: {})
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(Self.cardShown / Self.cardFull, anchor: .top)
                .frame(width: Self.cardShown, alignment: .top)
                .allowsHitTesting(false)
                .padding(.top, MB.Space.stageFoot)
            LookMiniPanel(backgroundID: backgroundID, height: 372 - Self.panelTop)
                .padding(.top, Self.panelTop)
        }
        .frame(width: 240, height: 372)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(LookTone.white.color.opacity(0.2), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of Home with " + MBSkinCatalog.background(backgroundID).title + " and " + MBSkinCatalog.skin(cardID).title)
        .accessibilityIdentifier("skin-preview")
    }
}
