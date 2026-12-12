#if DEBUG
import SwiftUI
import Countries

struct GalleryEmpireSaleLadder: View {
    @State private var step = 0

    private static let buyers: [(String, Double)] = [
        ("Northgate Capital", 31_000), ("An investment fund", 36_500), ("A local rival", 41_000),
    ]

    private var listing: SaleSummary.ListingLine {
        let count: Int = min(step, 3)
        var rungs: [SaleSummary.Rung] = (0..<count).map { (i: Int) -> SaleSummary.Rung in
            let price: Double = Self.buyers[i].1 * (step > 3 && i == 2 ? 1.08 : 1)
            return SaleSummary.Rung(id: i + 1, buyer: Self.buyers[i].0, icon: EmpireBuyerGlyph.icon(forBuyer: Self.buyers[i].0), priceMine: price,
                                    note: "Cash on completion.", expiresWeek: 0, isPlayer: false, patienceLeft: 3)
        }
        rungs.sort { (a: SaleSummary.Rung, b: SaleSummary.Rung) -> Bool in a.priceMine < b.priceMine }
        return SaleSummary.ListingLine(companyID: 0, route: "offers", pct: 100, since: 0, round: 0, reserveMine: 0, offers: rungs,
                                       low: 29_600, high: max(44_880, rungs.last?.priceMine ?? 0))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            SaleBidLadder(listing: listing, worth: 37_400, currencyCode: "GBP", currency: MBSample.currency) { (_: SaleSummary.Rung) in }
                .equatable()
            Button("Play") { play() }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("Play")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .mbCard()
        .padding(MB.Space.l)
        .background(MB.cardBottom)
    }

    private func play() {
        step = 0
        Task { @MainActor in
            for n in 1...4 {
                try? await Task.sleep(for: .milliseconds(n == 4 ? 600 : 60))
                step = n
            }
        }
    }
}

struct GalleryEmpireSaleMoment: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        Button("Play") {
            store.events.post(MBEvent(id: "sold-gallery-\(UUID().uuidString)", level: .moment, family: .dealSigned, title: "Company sold",
                                      text: "Albionstone Partners is sold to Northgate Capital. You keep \(MBSample.currency.short(412_000)) after the company's loans.",
                                      amount: 412_000, currencyCode: "GBP", companyID: nil, face: nil, crest: nil, layout: .sale, seal: "Sold",
                                      painting: "moment.sold", feel: .sealThud, sound: .stamp, link: nil, choices: [], messageID: nil))
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .accessibilityIdentifier("Play")
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MB.cardBottom)
    }
}

@MainActor
enum GalleryEmpireSale {
    static var entries: [GalleryEntry] {
        [
            GalleryEntry(id: "sale-ladder", title: "Bid ladder climbing", note: "Three rungs arrive, then the top rung rises by 8%.", changesGame: false,
                         run: { s, ent in GalleryViewPresenter.present(GalleryEmpireSaleLadder(), store: s, ent: ent) }),
            GalleryEntry(id: "sale-moment", title: "Sold moment", note: "The gold Sold card with its painting.", changesGame: false,
                         run: { s, ent in GalleryViewPresenter.present(GalleryEmpireSaleMoment(), store: s, ent: ent) }),
        ]
    }

    @ViewBuilder static func sample(_ id: String) -> some View {
        switch id {
        case "sale-moment": GalleryEmpireSaleMoment()
        default: GalleryEmpireSaleLadder()
        }
    }
}
#endif
