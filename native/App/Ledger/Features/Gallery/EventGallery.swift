#if DEBUG
import SwiftUI
import GameCore
import Finance
import Simulation

@MainActor
enum EventGallery {
    static var samples: [MBEventSample] { MBEventRouter.samples }

    static func fire(_ name: String, store: GameStore) -> Bool {
        let key: String = name.hasPrefix("ev.") ? String(name.dropFirst(3)) : name
        switch key {
        case "cashLow.low":
            store.events.setCashStage(.low)
        case "cashLow.critical":
            store.events.setCashStage(.critical)
        case "gameOver":
            store.previewGameOver()
            return true
        case "dayAlarm":
            _ = store.act { (e: inout GameEngine) -> Void in
                e.update { (s: inout GameState, _, _) -> Void in
                    let overdraw: Double = s.cash + 9_999_999
                    if s.companies.contains(where: { $0.status.isLive }) { Payments.playerPays(&s, overdraw, label: "Gallery") }
                }
            }
            store.nextDay()
            return true
        case "saveError":
            store.errorIsSave = true
            store.errorText = "The game could not be written to the phone's storage."
            return true
        default:
            break
        }
        guard let sample = samples.first(where: { $0.name == key }) else { return false }
        switch MBEventCatalog.spec(sample.row).drawn {
        case .inPlace, .none, .decisionCard:
            return false
        default:
            store.events.post(sample.make())
            return true
        }
    }

    static func breakdownSummary(store: GameStore) -> DecisionCardSummary? {
        guard let engine = store.engine else { return nil }
        let company = engine.state.companies.first(where: { $0.status.isLive })
        let name: String = company?.name ?? "your company"
        var m = Message(raw: [:])
        m.id = 9_001
        m.kind = "decision"
        m.from = name
        m.title = "A delivery van at \(name) breaks down"
        m.body = ""
        m.companyID = company?.id ?? 0
        m.status = "open"
        m.set("ev", "g_break")
        m.set("opts", .array([.object(["l": .string("Repair it")]), .object(["l": .string("Replace it")])]))
        return DecisionCardSummary.make(m, in: engine)
    }

    static func misconductSummary(store: GameStore) -> DecisionCardSummary? {
        guard let engine = store.engine else { return nil }
        var m = Message(raw: [:])
        m.id = 9_002
        m.kind = "decision"
        m.from = "Your accountant"
        m.title = "An unusual opportunity"
        m.body = "There is a way to save money. 1) Keep some sales off the books and pay less tax. 2) Report everything and pay in full. 3) Ask an adviser first."
        m.status = "open"
        m.set("opts", .array([.object(["l": .string("Keep some sales off the books")]), .object(["l": .string("Report everything")]), .object(["l": .string("Ask an adviser first")])]))
        m.set("data", .object(["id": .string("m_tax")]))
        return DecisionCardSummary.make(m, in: engine)
    }

    static func presentDecision(_ summary: DecisionCardSummary?, store: GameStore, ent: Entitlements) {
        guard let summary else { return }
        GalleryViewPresenter.present(EventGalleryDecisionHost(summary: summary, currencyCode: store.engine?.homeCurrencyCode ?? "GBP"), store: store, ent: ent)
    }
}

private struct EventGalleryDecisionHost: View {
    let summary: DecisionCardSummary
    let currencyCode: String
    @State private var open = true

    var body: some View {
        MB.cardBottom
            .ignoresSafeArea()
            .mbSheet(isPresented: $open, title: summary.sender, detent: .fit) {
                MBDecisionCard(summary: summary, state: .asked, currencyCode: currencyCode, onOpen: {}, onAnswer: { _ in }, onOpenInbox: {}, onOpenLink: { _ in })
            }
    }
}
#endif
