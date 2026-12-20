#if DEBUG
import SwiftUI

struct GalleryEmpireSaleMoment: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        Button("Play") {
            store.events.post(MBEvent(id: "sold-gallery-\(UUID().uuidString)", level: .moment, family: .dealSigned, title: "Company sold",
                                      text: "Albionstone Partners is sold to Northgate Capital. You keep \(MBSample.currency.compact(412_000)) after the company's loans.",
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
            GalleryEntry(id: "sale-moment", title: "Sold moment", note: "The gold Sold card with its painting.", changesGame: false,
                         run: { s, ent in GalleryViewPresenter.present(GalleryEmpireSaleMoment(), store: s, ent: ent) }),
        ]
    }

    @ViewBuilder static func sample(_ id: String) -> some View {
        GalleryEmpireSaleMoment()
    }
}
#endif
