import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct CompanySellSheet: View {
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    @State private var percent = 100.0
    @State private var quote: CompanySale.PublicQuote?

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                content(e, co)
            } else {
                MBEmptyState.nothingYet(title: "This company is no longer yours.", action: nil)
            }
        }
        .mbSheetTitle("Go public")
        .task(id: Int(saturating: percent.rounded())) {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, let e = store.engine else { return }
            quote = e.publicQuote(companyID: companyID, percent: Int(saturating: percent.rounded()))
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let pct: Int = Int(saturating: percent.rounded())
        let shown = Binding<Double>(get: { percent }, set: { (v: Double) in percent = (v / 5).rounded() * 5 })
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(co.name) \u{00B7} you own \(Figures.percentPoints(co.ownership, decimals: 0))").mbText(.caption, color: MB.inkSoft)
            Text(pct >= 100 ? "All of your part" : "\(Figures.percentPoints(Double(pct), decimals: 0)) of your part").mbText(.cardTitle)
            MBSlider(value: shown, range: 10...100, step: 5, marks: [], label: "Share of your part to sell")
                .accessibilityIdentifier("sell-percent")
            OwnershipBar(segments: [
                .init(id: "kept", label: "Kept", percent: Double(100 - pct), isYou: true),
                .init(id: "sold", label: "Sold", percent: Double(pct), isYou: false),
            ])
            Text("Shares list at a small discount. You keep control.").mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if let q = quote {
                figures(q, cur)
                if let why = q.problem { Text(why).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                action(q, co)
            }
        }
    }

    private func line(_ label: String, _ value: Double, _ cur: Currency, prefix: String = "", strong: Bool = false) -> some View {
        HStack {
            Text(label).mbText(strong ? .bodyStrong : .body, color: strong ? MB.ink : MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            if !prefix.isEmpty { Text(prefix).mbText(.rowFigure, color: strong ? MB.ink : MB.inkSoft) }
            MBRollingFigure(value: value, currency: cur, role: .rowFigure, feedback: false)
        }
    }

    private func figures(_ q: CompanySale.PublicQuote, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            line("Expected price", q.expected, cur)
            line("Fee and tax", q.fee + q.tax, cur, prefix: "\u{2212}")
            line("You get", q.youGet, cur, strong: true)
            HStack {
                Text("You keep").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(q.ownershipAfter < 0.5 ? "Nothing: sold" : "\(Figures.percentPoints(q.ownershipAfter, decimals: 0))").mbText(.rowFigure).monospacedDigit()
            }
        }
    }

    private func action(_ q: CompanySale.PublicQuote, _ co: Company) -> some View {
        MBConfirmButton(title: "Go public", doneTitle: "Listed", tone: .danger, identifier: "sell-go") { start(q, co) }
            .disabled(q.problem != nil)
            .accessibilityHint(q.problem ?? "")
    }

    private func start(_ q: CompanySale.PublicQuote, _ co: Company) {
        let id: Int = companyID
        let pct: Int = q.pct
        let name: String = co.name
        switch store.act({ $0.goPublic(companyID: id, percent: pct) }) {
        case .started?:
            dismiss()
            if let e = store.engine {
                events.post(MBEvent(id: "listed-\(id)", level: .moment, family: .dealSigned, title: "Listed", text: "\(name) is listed on the stock exchange.",
                                    amount: q.youGet, currencyCode: e.currency(for: co).country.currencyCode, companyID: id, face: nil,
                                    crest: EmpireArt.company(id, in: e), layout: .listing, seal: "Listed", painting: "moment.listed",
                                    feel: .bell, sound: .closingBell, link: nil, choices: [], messageID: nil))
            }
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil: break
        }
    }
}
