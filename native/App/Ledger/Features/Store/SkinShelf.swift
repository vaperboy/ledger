import SwiftUI
import Simulation
import Countries

extension GameStore {
    var skinCard: MBBankCardSummary {
        memo("skinCard") { GameStore.skinPreviewCard(engine: $0) } ?? GameStore.skinPreviewCard(engine: nil)
    }

    var homeCardFigures: (balance: String, digits: String) {
        memo("homeCardFigures") { StoreLooks.homeFigures($0) } ?? StoreLooks.homeFigures(nil)
    }

    static func skinPreviewCard(engine: GameEngine?) -> MBBankCardSummary {
        if let e = engine { return HomeSummary.makeNetWorth(e, liveCount: e.state.liveCompanies.count).card }
        let code: String = Locale.current.currency?.identifier ?? "GBP"
        let countries: [Country] = ((try? CountryBook.bundled())?.countries) ?? []
        let country: Country? = countries.first { (c: Country) -> Bool in c.currencyCode == code } ?? countries.first
        let currency: Currency = country.map { (c: Country) -> Currency in Currency(country: c, rates: ExchangeRates()) } ?? MBSample.currency
        return MBBankCardSummary(label: "Net worth", amount: 0, currency: currency, changeMonth: nil, changeWeek: nil, numberLine: "",
                                 holder: ProfileLocal.shared.shown(""), holderCaption: "HOLDER", expCaption: "EXP", expText: "",
                                 spoken: "Net worth")
    }
}

struct SkinFace: View {
    @Environment(GameStore.self) private var store: GameStore?
    var item: MBSkinItem
    var width: CGFloat

    var body: some View {
        switch item.kind {
        case .bankCard:
            MBBankCard(summary: store?.skinCard ?? GameStore.skinPreviewCard(engine: nil), style: .net, skin: MBSkinCatalog.skin(item.id))
                .frame(width: MBBankCard.Size.home.width, height: MBBankCard.Size.home.height)
                .scaleEffect(width / MBBankCard.Size.home.width)
                .frame(width: width, height: width * MBBankCard.Size.home.height / MBBankCard.Size.home.width)
                .allowsHitTesting(false)
        case .screenBackground:
            ZStack {
                RoundedRectangle(cornerRadius: width * 0.1, style: .continuous).fill(item.rarity.color.opacity(0.25))
                if let art = item.art { MBArt(art, contentMode: .fill, anchor: .top) }
            }
            .frame(width: width, height: width * 1.4)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.1, style: .continuous))
            .mbGlow(item.rarity.color.opacity(0.5), radius: width * 0.12)
        }
    }
}
