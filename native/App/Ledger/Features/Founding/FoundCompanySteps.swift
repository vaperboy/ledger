import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum ShopLook {
    static let signs = ["board", "painted", "neon"]

    static func signTitle(_ s: String) -> String { s == "painted" ? "Painted" : s == "neon" ? "Neon" : "Board" }
}

enum OpeningSize: String, CaseIterable {
    case small, standard, all

    var title: String { self == .small ? "Small" : self == .standard ? "Standard" : "All in" }

    func apply(_ c: inout SetupChoices) {
        c.stock = self == .small ? .half : .full
        c.optionalEquipment = self == .all
        c.team = self == .all ? .standard : .minimum
    }

    static func of(_ c: SetupChoices) -> OpeningSize? {
        OpeningSize.allCases.first { size in
            var t = c
            size.apply(&t)
            return t == c
        }
    }
}

struct ShopFront: View {
    var name: String
    var colour: String
    var sign: String

    var body: some View {
        let pair = PosterColours.pair(colour)
        VStack(spacing: MB.Space.s) {
            Text(name)
                .mbText(.cardTitle, color: sign == "neon" ? pair.0 : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, MB.Space.m)
                .padding(.vertical, MB.Space.xs)
                .frame(maxWidth: .infinity)
                .background(sign == "board" ? pair.1 : (sign == "painted" ? pair.0 : MB.picturePlate))
            HStack(spacing: MB.Space.s) {
                Rectangle().fill(MB.well)
                Rectangle().fill(pair.1).frame(width: 44)
                Rectangle().fill(MB.well)
            }
            .frame(height: 64)
        }
        .padding(MB.Space.m)
        .background(pair.0.opacity(0.35), in: RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Shop front with the sign \(name), \(ShopLook.signTitle(sign))")
    }
}

extension FoundCompanyScreen {
    private var trade: Trade? { store.engine?.data.catalog[draft.tradeID] }

    private var shownName: String {
        let typed = draft.name.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? (trade?.name ?? "Your company") : typed
    }

    private var waiting: some View {
        MBScroll { MBSkeletonCard(kind: .wide) }
    }

    @ViewBuilder var aboutStep: some View {
        if let s = summary, let t = trade, let choice = s.trades.first(where: { $0.id == draft.tradeID }) {
            MBScroll {
                MBPictureBand(art: .cell(sheet: "premises", cell: choice.premisesKey), kind: "", height: 150)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(t.name).mbText(.cardTitle)
                    Text(t.blurb).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .top, spacing: MB.Space.m) {
                    if let cost = choice.cost { fact(s.currency.amount(cost), "to open") }
                    if let payback = choice.payback { fact(payback, "to earn back") }
                    if let people = store.engine.flatMap({ estimator.done[StartEstimator.key($0, draft.tradeID, draft.cityID)]?.facts.staffCount }) {
                        fact("\(people)", people == 1 ? "person to start" : "people to start")
                    }
                }
                if let c = s.crowding {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("\(c.open) in \(c.cityName) already").mbText(.name)
                        GeometryReader { (g: GeometryProxy) in
                            ZStack(alignment: .leading) {
                                Capsule().fill(MB.well)
                                Capsule().fill(c.room > 0 ? MB.gain : MB.caution).frame(width: g.size.width * c.share)
                            }
                        }
                        .frame(height: 6)
                        Text(c.room > 0 ? "Room for \(c.room) more" : "No room for more just now").mbText(.caption, color: MB.inkSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                if s.brands > 0 {
                    NavigationLink { FranchisesView() } label: {
                        MBRow(title: "Take a franchise", subtitle: "\(s.brands) \(s.brands == 1 ? "brand looks" : "brands look") for people to run this trade", chevron: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("new-company-franchise")
                }
                Text("Nothing is guaranteed: a new business can lose money at first.")
                    .mbText(.caption, color: MB.inkFaint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            waiting
        }
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.rowFigure).minimumScaleFactor(0.7).lineLimit(2)
            Text(label).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder var placeStep: some View {
        if let s = summary, let plan = s.plan, trade != nil {
            MBScroll {
                Text(picksPlace ? "Pick a place" : "Where you work").mbText(.cardTitle).frame(maxWidth: .infinity, alignment: .leading)
                cityChip("City: \(s.cityName)").frame(maxWidth: .infinity, alignment: .leading)
                if mapNeed != nil { FoundingMapDoor { onMap = true } }
                SalesChannelPicker(tradeID: draft.tradeID, channel: Binding(get: { draft.choices.channel ?? .consumers }, set: { draft.choices.channel = $0 }))
                FoundingPlaceStep(plan: plan, currency: s.currency, refusal: s.placeRefusal, rentIndex: rentBinding(plan), buying: buyBinding(plan))
            }
        } else {
            waiting
        }
    }

    var lookStep: some View {
        MBScroll {
            Text("Make it yours").mbText(.cardTitle).frame(maxWidth: .infinity, alignment: .leading)
            ShopFront(name: shownName, colour: draft.choices.colour.isEmpty ? PosterColours.shop[0] : draft.choices.colour,
                      sign: draft.choices.sign.isEmpty ? ShopLook.signs[0] : draft.choices.sign)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Name on the sign").mbText(.name)
                MBField(text: $draft.name, placeholder: trade?.name ?? "").accessibilityIdentifier("new-company-name")
                Text("Leave it empty and one is chosen for you.").mbText(.caption, color: MB.inkFaint)
                if NameFilter.isBlocked(draft.name) { Text("That name is not allowed.").mbText(.caption, color: MB.loss) }
            }
            HStack(spacing: MB.Space.xs) {
                ForEach(Array(PosterColours.shop.enumerated()), id: \.element) { (i: Int, id: String) in
                    let chosen: Bool = draft.choices.colour == id
                    Button { MBHaptics.play(.select); draft.choices.colour = id } label: {
                        Circle()
                            .fill(LinearGradient(colors: [PosterColours.pair(id).0, PosterColours.pair(id).1], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 30, height: 30)
                            .overlay { Circle().strokeBorder(chosen ? MB.ink : Color.clear, lineWidth: 2) }
                            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Colour \(i + 1)")
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier("shop-colour-\(id)")
                }
            }
            MBSegmented(selection: Binding(get: { draft.choices.sign.isEmpty ? ShopLook.signs[0] : draft.choices.sign }, set: { draft.choices.sign = $0 }),
                        items: ShopLook.signs, title: ShopLook.signTitle, style: .tabs, label: "Sign")
        }
    }

    @ViewBuilder var readyStep: some View {
        if let s = summary, let plan = s.plan {
            MBScroll {
                Text("Ready to open").mbText(.cardTitle).frame(maxWidth: .infinity, alignment: .leading)
                MBSegmented(selection: Binding(get: { OpeningSize.of(draft.choices)?.rawValue ?? "" }, set: { OpeningSize(rawValue: $0)?.apply(&draft.choices) }),
                            items: OpeningSize.allCases.map(\.rawValue), title: { OpeningSize(rawValue: $0)?.title ?? $0 }, style: .tabs, label: "How big to open",
                            identifier: { "opening-size-" + $0 })
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Team").mbText(.name)
                    MBSegmented(selection: Binding(get: { draft.choices.team == .standard }, set: { draft.choices.team = $0 ? .standard : .minimum }),
                                items: [false, true], title: { $0 ? "Full team" : "Core team" }, style: .tabs, label: "Team")
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Extra equipment").mbText(.name)
                    MBSegmented(selection: Binding(get: { draft.choices.optionalEquipment }, set: { draft.choices.optionalEquipment = $0 }),
                                items: [false, true], title: { $0 ? "Buy it now" : "Later" }, style: .tabs, label: "Extra equipment")
                }
                if plan.estimate.stock > 0 { stockCard(plan) }
                HStack(alignment: .firstTextBaseline) {
                    Text("You pay now").mbText(.body, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: plan.payToday, currency: s.currency, role: .cardFigure, kind: .cost)
                }
                FoundingOpenCost(toOpen: s.trades.first { $0.id == draft.tradeID }?.cost, payNow: plan.payToday, staysWithYou: plan.firstRun == nil, currency: s.currency)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(plan.risks.first ?? (plan.shortfall > 0 ? "Short by \(short(plan.shortfall)): opening waits for money." : "The money covers it."))
                    .mbText(.caption, color: plan.shortfall > 0 || !plan.risks.isEmpty ? MB.caution : MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            waiting
        }
    }

    @ViewBuilder var signStep: some View {
        if let s = summary, let plan = s.plan {
            MBScroll(lazy: false) {
                Text("Sign").mbText(.cardTitle).frame(maxWidth: .infinity, alignment: .leading)
                Text(shownName).mbText(.name).frame(maxWidth: .infinity, alignment: .leading)
                if let quote = plan.firstRun { MoneySources(quote: quote, currency: s.currency) }
                FoundingTotalCard(plan: plan, currency: s.currency, toOpen: s.trades.first { $0.id == draft.tradeID }?.cost) { showDetails = true }
                card {
                    if let monthly = s.monthly { MBRow(title: "Each month after opening") { Text("about " + short(monthly.total)).mbText(.rowFigure, color: MB.ink) } }
                    MBRow(title: "Premises") { Text(premisesText(plan)).mbText(.body, color: MB.ink).multilineTextAlignment(.trailing) }
                    MBRow(title: "How you sell") { Text((draft.choices.channel ?? .consumers).title).mbText(.body, color: MB.ink) }
                }
                if plan.shortfall > 0 || !plan.risks.isEmpty {
                    card {
                        Text("Risks").mbText(.cardTitle, color: MB.ink)
                        ForEach(Array(plan.risks.enumerated()), id: \.offset) { (_: Int, r: String) in
                            Text(r).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                        if plan.shortfall > 0 {
                            Text("Short by \(short(plan.shortfall)): opening waits for money.").mbText(.caption, color: MB.caution)
                        }
                    }
                }
                MBSignaturePad(ink: $signature)
                    .coachAnchor(.foundSign, enabled: !signature.isReal)
            }
        } else {
            waiting
        }
    }
}

struct FoundingPlaceStep: View {
    var plan: NewCompanyPlan
    var currency: Currency
    var refusal: String?
    @Binding var rentIndex: Int?
    @Binding var buying: Bool

    var body: some View {
        PremisesPicker(plan: plan, cur: currency, refusal: refusal, rentIndex: $rentIndex, buying: $buying)
    }
}

private struct MoneySources: View {
    var quote: FirstRunQuote
    var currency: Currency

    var body: some View {
        let parts: [(String, Double, Color)] = [("Your savings", quote.savings, MB.brass), ("Bank loan", quote.loan, MB.caution), ("Grant", quote.grant, MB.gain)]
        let total: Double = parts.reduce(0) { $0 + max(0, $1.1) }
        GeometryReader { (g: GeometryProxy) in
            HStack(spacing: MB.Space.xxs) {
                ForEach(parts.indices, id: \.self) { (i: Int) in
                    if parts[i].1 > 0 && total > 0 {
                        Rectangle().fill(parts[i].2).frame(width: max(2, (g.size.width - MB.Space.s) * parts[i].1 / total))
                    }
                }
            }
        }
        .frame(height: 12)
        .clipShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Savings \(currency.amount(quote.savings)), bank loan \(currency.amount(quote.loan)), grant \(currency.amount(quote.grant))")
    }
}
