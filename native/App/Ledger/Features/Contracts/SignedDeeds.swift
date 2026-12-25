import SwiftUI
import GameCore
import Simulation

struct SignedDeedList: View {
    var title = "Signed papers"
    var key: String? = nil
    var older = false
    @Environment(GameStore.self) private var store
    @State private var opened: SignedDeed?

    private var deeds: [SignedDeed] {
        guard let engine = store.engine else { return [] }
        return key.map { (k: String) -> [SignedDeed] in engine.signedDeeds(key: k) } ?? engine.signedDeeds
    }

    var body: some View {
        if !deeds.isEmpty || older {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(title).mbText(.cardTitle, color: MB.ink)
                if deeds.isEmpty {
                    Text(SignedDeedWords.older).mbText(.caption, color: MB.inkSoft)
                        .accessibilityIdentifier("signed-before-records")
                }
                ForEach(deeds) { (d: SignedDeed) in
                    Button {
                        MBHaptics.play(.tick)
                        opened = d
                    } label: {
                        MBRow(title: d.heading, subtitle: "\(d.title) \u{00B7} \(BuildText.day(d.day))", chevron: true) {
                            Text(store.compact(d.amount)).mbText(.rowFigure, color: MB.ink)
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("signed-paper-\(d.id)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .fullScreenCover(item: $opened) { (d: SignedDeed) in
                SignedDeedPage(deed: d) { opened = nil }
                    .environment(store)
            }
        }
    }
}

enum SignedDeedWords {
    static let older = "Signed before records were kept."
}

struct SignedDeedPage: View {
    let deed: SignedDeed
    let close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        PaperSignPage(title: deed.title, heading: deed.heading) {
            VStack(spacing: 0) {
                PaperRow(line: ContractRowLine("Amount", store.engine?.homeCurrency.amount(deed.amount) ?? ""))
                PaperRow(line: ContractRowLine("With", deed.party))
                PaperRow(line: ContractRowLine("Signed", BuildText.day(deed.day)))
            }
            PaperSignature(ink: SignatureInk(encoded: deed.signature))
                .overlay(alignment: .trailing) { PaperStamp().padding(.trailing, MB.Space.l) }
        }
        .mbBack(close)
        .accessibilityIdentifier("signed-paper")
    }
}
