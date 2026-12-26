import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct GroupBrandCompanyPage: View {
    @Environment(GameStore.self) private var store
    var companyID: Int
    @State private var pending: PendingAction?

    var body: some View {
        MBTaskPage(title: store.engine?.state.company(companyID)?.name ?? "Brand", subtitle: "Brand") {
            if let e = store.engine, let co = e.state.company(companyID) { content(e, co) }
        }
        .modifier(CompanyColours(companyID: companyID))
        .mbConfirm($pending)
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let id: Int = companyID
        let s: BrandSummary = store.summary("brand.\(id)") { (engine: GameEngine) -> BrandSummary in BrandSummary.make(engine, companyID: id) }
            ?? BrandSummary.make(e, companyID: id)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(s.headline).mbText(.pageTitle, color: MB.inkBright)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            MBMeterRow(title: s.city, value: Figures.percentPoints(s.awareness, decimals: 0), detail: StandingWords.awareness(s.awareness), fraction: s.awareness / 100)
            ForEach(s.places) { (p: KnownPlace) in
                MBMeterRow(title: p.title, value: Figures.percent(p.share, decimals: 0), detail: p.settling ? "New place, still becoming known" : "", fraction: p.share)
            }
            Text("Make it stronger").mbText(.cardTitle, color: MB.inkBright).padding(.top, MB.Space.m)
            ForEach(e.brandActionOffers(companyID: companyID)) { (o: BrandActions.Offer) in
                action(o, e.currency(for: co))
                MBHairline()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func action(_ o: BrandActions.Offer, _ cur: Currency) -> some View {
        let effect: String = o.kind == .newLook ? "Better known" : "Better name"
        return Button { buy(o, cur) } label: {
            MBRow(title: o.kind.title, subtitle: o.refusal ?? effect + ", +" + Figures.percentPoints(o.gain, decimals: 0),
                  leading: { MBIconView(o.kind == .newLook ? .star : .team, size: MB.Icon.m, color: MB.brass) },
                  trailing: { Text(cur.compact(o.cost)).mbText(.rowFigure, color: o.refusal == nil ? MB.ink : MB.inkFaint) })
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(o.refusal != nil)
        .accessibilityIdentifier("growth-" + o.kind.rawValue.lowercased())
    }

    private func buy(_ o: BrandActions.Offer, _ cur: Currency) {
        let cid: Int = companyID
        let kind: BrandActions.Kind = o.kind
        pending = PendingAction(title: "\(kind.title)?", message: "Paid now from your account. It can be done again in \(kind.cooldownWeeks.weeksText).",
                                button: "Pay \(cur.compact(o.cost))", amount: o.cost, currency: cur, tone: .investment, icon: "sparkles") {
            if let why = store.act({ $0.runBrandAction(companyID: cid, kind: kind) }) ?? nil {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                store.show("\(kind.title) is done.", tone: "good")
            }
        }
    }
}
