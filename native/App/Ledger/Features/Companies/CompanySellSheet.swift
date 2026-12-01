import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct OwnershipBar: View {
    struct Segment: Identifiable, Equatable {
        var id: String
        var label: String
        var share: Double
        var isYou: Bool
    }

    var segments: [Segment]

    var body: some View {
        let total: Double = max(segments.reduce(0) { $0 + $1.share }, 0.0001)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(segments) { (s: Segment) in
                        Capsule()
                            .fill(s.isYou ? MB.brass.opacity(0.85) : MB.well)
                            .overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
                            .frame(width: max(0, (geo.size.width - 2 * CGFloat(max(segments.count - 1, 0))) * CGFloat(s.share / total)))
                    }
                }
                .animation(MBMotion.enter, value: segments)
            }
            .frame(height: 10)
            HStack(spacing: MB.Space.m) {
                ForEach(segments) { (s: Segment) in
                    Text("\(s.label) \(Int(saturating: s.share.rounded()))%").mbText(.micro, color: s.isYou ? MB.brass : MB.inkSoft)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(segments.map { "\($0.label) \(Int(saturating: $0.share.rounded())) percent" }.joined(separator: ", "))
    }
}

struct CompanySellSheet: View {
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    @State private var percent = 100.0
    @State private var method: CompanySale.Method = .offers
    @State private var quote: CompanySale.Quote?

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                content(e, co)
            } else {
                MBEmptyState(drawing: .nothingYet, title: "This company is no longer yours.", action: nil)
            }
        }
        .mbSheetTitle("Sell or go public")
        .task(id: "\(Int(saturating: percent.rounded()))-\(method)") {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, let e = store.engine else { return }
            quote = e.saleQuote(companyID: companyID, percent: Int(saturating: percent.rounded()), method: method)
        }
    }

    private static func title(_ m: CompanySale.Method) -> String {
        switch m {
        case .offers: return "Offers"
        case .auction: return "Auction"
        case .ipo: return "Go public"
        }
    }

    private static func blurb(_ m: CompanySale.Method) -> String {
        switch m {
        case .offers: return "Buyers make offers. You answer or wait."
        case .auction: return "Three weekly rounds. You set the lowest price."
        case .ipo: return "Shares list at a small discount. You keep control."
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let pct: Int = Int(saturating: percent.rounded())
        let shown = Binding<Double>(get: { percent }, set: { (v: Double) in percent = (v / 5).rounded() * 5 })
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(co.name) \u{00B7} you own \(Int(saturating: co.ownership.rounded()))%").mbText(.caption, color: MB.inkSoft).lineLimit(1)
            Text(pct >= 100 ? "All of your part" : "\(pct)% of your part").mbText(.cardTitle)
            MBSlider(value: shown, range: 10...100, step: 5, marks: [], label: "Share of your part to sell")
                .accessibilityIdentifier("sell-percent")
            OwnershipBar(segments: [
                .init(id: "kept", label: "Kept", share: Double(100 - pct), isYou: true),
                .init(id: "sold", label: "Sold", share: Double(pct), isYou: false),
            ])
            MBSegmented(selection: $method, items: [CompanySale.Method.offers, .auction, .ipo], title: { (m: CompanySale.Method) -> String in Self.title(m) }, style: .tabs, label: "Sale method")
                .accessibilityIdentifier("sell-method")
            Text(Self.blurb(method)).mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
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

    private func figures(_ q: CompanySale.Quote, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            line(q.method == .offers ? "Likely price" : "Expected price", q.expected, cur)
            line("Fee and tax", q.fee + q.tax, cur, prefix: "\u{2212}")
            line("You get", q.youGet, cur, strong: true)
            HStack {
                Text("You keep").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(q.ownershipAfter < 0.5 ? "Nothing: sold" : "\(Int(saturating: q.ownershipAfter.rounded()))%").mbText(.rowFigure).monospacedDigit()
            }
            if q.method == .auction { line("Lowest accepted", q.reserve, cur) }
        }
    }

    @ViewBuilder private func action(_ q: CompanySale.Quote, _ co: Company) -> some View {
        Group {
            switch q.method {
            case .offers:
                Button("Put on the market") { start(q, co) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("sell-go")
            case .auction:
                MBHoldButton(title: "Hold to start the auction", doneTitle: "Started", tone: .danger, identifier: "sell-go") { start(q, co) }
            case .ipo:
                MBHoldButton(title: "Hold to go public", doneTitle: "Listed", tone: .danger, identifier: "sell-go") { start(q, co) }
            }
        }
        .disabled(q.problem != nil)
        .accessibilityHint(q.problem ?? "")
    }

    private func start(_ q: CompanySale.Quote, _ co: Company) {
        let id: Int = companyID
        let pct: Int = q.pct
        let method: CompanySale.Method = q.method
        let name: String = co.name
        switch store.act({ $0.startSale(companyID: id, percent: pct, method: method, reserve: q.reserve) }) {
        case .started?:
            dismiss()
            if method == .ipo, let e = store.engine {
                events.post(MBEvent(id: "listed-\(id)", level: .moment, family: .dealSigned, title: "Listed", text: "\(name) is listed on the stock exchange.",
                                    amount: q.youGet, currencyCode: e.currency(for: co).country.currencyCode, companyID: id, face: nil,
                                    crest: EmpireArt.company(id, in: e), layout: .listing, seal: "Listed", painting: "moment.listed",
                                    feel: .bell, sound: .closingBell, link: nil, choices: [], messageID: nil))
            } else {
                store.show("\(name) is on the market. Watch the offers come in.", tone: "good")
                MBHaptics.play(.stamp)
            }
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil: break
        }
    }
}
