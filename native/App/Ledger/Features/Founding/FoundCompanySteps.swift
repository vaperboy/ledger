import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum ShopLook {
    static let signs = ["board", "painted", "neon"]

    static func signTitle(_ s: String) -> String { s == "painted" ? "Painted" : s == "neon" ? "Neon" : "Board" }

    static func asksForSign(_ premisesKind: String?) -> Bool {
        premisesKind != nil && premisesKind != "none" && premisesKind != "home"
    }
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
    var tradeID: String = ""
    var premisesKey: String = "shop-small"
    var atHome = false
    var height: CGFloat = 220

    var body: some View {
        VStack(spacing: MB.Space.s) {
            picture
            CompanySign(name: name, logoID: "", tradeID: tradeID, hue: colour, mark: "", style: SignStyle(rawValue: sign) ?? .board, lettering: .clean)
        }
    }

    @ViewBuilder private var picture: some View {
        let art: MBArtKey = .cell(sheet: "premises", cell: premisesKey)
        if atHome || tradeID.isEmpty {
            MBPictureBand(art: art, kind: "", height: height)
        } else {
            CompanyTradeScene(tradeID: tradeID, fallback: art, height: height)
        }
    }
}

struct OpeningOptions: Equatable {
    var team: Bool
    var equipment: Bool
    var stock: Bool
    var equipmentCost: Double

    var any: Bool { team || equipment || stock }

    init(_ plan: NewCompanyPlan) {
        equipmentCost = (plan.lines + plan.notChosen).first { $0.id == "optEq" }?.amount ?? 0
        team = plan.estimate.firstPayroll - plan.estimate.minimumPayroll > 0
        equipment = equipmentCost > 0
        stock = plan.estimate.stock > 0
    }

    static func teamLine(heads: Int, monthly: String, hiredLater: Bool) -> String {
        let people: String = heads == 0 ? "Only you" : "\(heads) \(heads == 1 ? "person" : "people"), \(monthly) a month"
        return hiredLater ? people + ". Hire the extra ones after opening." : people
    }

    static func stockLine(_ stock: SetupChoices.Stock, amount: String) -> String {
        switch stock {
        case .full: return "Full shelves: \(amount), bought the day you open."
        case .half: return "Half shelves: \(amount), bought the day you open."
        case .none: return "Nothing to sell until you buy goods."
        }
    }

    static func next(_ stock: SetupChoices.Stock) -> SetupChoices.Stock {
        stock == .full ? .half : stock == .half ? .none : .full
    }
}

extension FoundCompanyScreen {
    private var trade: Trade? { store.engine?.data.catalog[draft.tradeID] }

    private var suggestedName: String {
        store.engine?.suggestedCompanyName(tradeID: draft.tradeID) ?? "Your company"
    }

    var shownName: String {
        let typed = draft.name.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? suggestedName : typed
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
                    if let cost = s.plan?.tradeID == choice.id ? s.plan?.price : choice.cost { fact(s.currency.amount(cost), "to open, in all") }
                    if let payback = choice.payback { fact(payback, "to earn back") }
                    if let people = store.engine.flatMap({ estimator.done[StartEstimator.key($0, draft.tradeID, draft.cityID)]?.facts.staffCount }) {
                        fact("\(people)", people == 1 ? "person to start" : "people to start")
                    }
                }
                if let c = s.crowding {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("\(c.open.whole) in \(c.cityName) already").mbText(.name)
                        GeometryReader { (g: GeometryProxy) in
                            ZStack(alignment: .leading) {
                                Capsule().fill(MB.well)
                                Capsule().fill(c.room > 0 ? MB.gain : MB.caution).frame(width: g.size.width * c.share)
                            }
                        }
                        .frame(height: 6)
                        Text(c.room > 0 ? "Room for \(c.room.whole) more" : "No room for more just now").mbText(.caption, color: MB.inkSoft)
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
                cityChip("City: \(s.cityName)").frame(maxWidth: .infinity, alignment: .leading)
                if mapNeed != nil { FoundingMapDoor { onMap = true } }
                SalesChannelPicker(tradeID: draft.tradeID, channel: Binding(get: { draft.choices.channel ?? .consumers }, set: { draft.choices.channel = $0 }))
                FoundingPlaceStep(plan: plan, currency: s.currency, refusal: s.placeRefusal, rentIndex: rentBinding(plan), buying: buyBinding(plan))
                FoundingInAll(plan: plan, currency: s.currency)
            }
        } else {
            waiting
        }
    }

    var lookStep: some View {
        let asksForSign: Bool = ShopLook.asksForSign(trade?.premisesKind)
        let sign: String = draft.choices.sign.isEmpty ? ShopLook.signs[0] : draft.choices.sign
        let premisesKey: String = summary?.trades.first { $0.id == draft.tradeID }?.premisesKey ?? "home-small"
        return MBScroll {
            ShopFront(name: shownName, colour: draft.choices.colour, sign: sign, tradeID: draft.tradeID, premisesKey: premisesKey, atHome: !asksForSign)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(asksForSign ? "Name on the sign" : "Company name").mbText(.name)
                MBField(text: $draft.name, placeholder: suggestedName).accessibilityIdentifier("new-company-name")
                if NameFilter.isBlocked(draft.name) { Text("That name is not allowed.").mbText(.caption, color: MB.loss) }
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Colour").mbText(.name).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: MB.Space.xs) {
                    ForEach(Array(PosterColours.shop.enumerated()), id: \.element) { (i: Int, id: String) in
                        colourDot(i, id)
                    }
                }
            }
            if asksForSign {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Sign").mbText(.name).frame(maxWidth: .infinity, alignment: .leading)
                    MBSegmented(selection: Binding(get: { sign }, set: { draft.choices.sign = $0 }),
                                items: ShopLook.signs, title: ShopLook.signTitle, style: .tabs, label: "Sign")
                }
            }
        }
    }

    private func colourDot(_ i: Int, _ id: String) -> some View {
        let chosen: Bool = draft.choices.colour == id
        return Button { MBHaptics.play(.select); draft.choices.colour = id } label: {
            Circle()
                .fill(LinearGradient(colors: [PosterColours.pair(id).0, PosterColours.pair(id).1], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 30, height: 30)
                .overlay { Circle().strokeBorder(chosen ? MBInk(MB.ink) : MBInk(Color.clear), lineWidth: 2) }
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Colour \(i + 1)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("shop-colour-\(id)")
    }

    @ViewBuilder var readyStep: some View {
        if let s = summary, let plan = s.plan, let choice = s.trades.first(where: { $0.id == draft.tradeID }) {
            let options = OpeningOptions(plan)
            let short: Bool = plan.shortfall > 0 || plan.isShortOfMoney
            MBScroll {
                MBPictureBand(art: .cell(sheet: "premises", cell: choice.premisesKey), kind: "", height: 150)
                if options.any {
                    openingSizes
                    openingRows(plan, options)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("You pay now").mbText(.body, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: plan.payToday, currency: s.currency, role: .cardFigure, kind: .cost)
                }
                FoundingPayParts(plan: plan, currency: s.currency)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(readyNote(plan))
                    .mbText(.caption, color: short ? MB.caution : MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            waiting
        }
    }

    private func readyNote(_ plan: NewCompanyPlan) -> String {
        if plan.shortfall > 0 { return "Short by \(short(plan.shortfall)): opening waits for money." }
        if plan.isShortOfMoney, let risk = plan.risks.first { return risk }
        return "The money covers it. It earns nothing until it is open."
    }

    private var openingSizes: some View {
        let chosen: OpeningSize? = OpeningSize.of(draft.choices)
        let items: [String] = OpeningSize.allCases.map(\.rawValue) + (chosen == nil ? ["own"] : [])
        return MBSegmented(selection: Binding(get: { chosen?.rawValue ?? "own" }, set: { OpeningSize(rawValue: $0)?.apply(&draft.choices) }),
                           items: items, title: { OpeningSize(rawValue: $0)?.title ?? "Yours" }, style: .tabs, label: "How big to open",
                           identifier: { "opening-size-" + $0 })
    }

    private func openingRows(_ plan: NewCompanyPlan, _ options: OpeningOptions) -> some View {
        let full: Bool = draft.choices.team == .standard
        let extra: Bool = draft.choices.optionalEquipment
        let later: Bool = plan.firstRun == nil
        return card {
            if options.team {
                openingRow(full ? "Full team" : "Core team",
                           OpeningOptions.teamLine(heads: full ? plan.estimate.heads : plan.estimate.coreHeads,
                                                   monthly: short(full ? plan.estimate.firstPayroll : plan.estimate.minimumPayroll), hiredLater: full && later),
                           id: "opening-team") { draft.choices.team = full ? .minimum : .standard }
            }
            if options.equipment {
                openingRow(extra ? "Extra equipment: yes" : "Extra equipment: later",
                           short(options.equipmentCost) + (extra && later ? ". Buy it after opening." : ""),
                           id: "opening-equipment") { draft.choices.optionalEquipment = !extra }
            }
            if options.stock {
                openingRow("Opening goods",
                           OpeningOptions.stockLine(draft.choices.stock, amount: short(plan.lines.first { $0.id == "stock" }?.amount ?? 0)),
                           id: "opening-stock") { draft.choices.stock = OpeningOptions.next(draft.choices.stock) }
            }
        }
    }

    private func openingRow(_ title: String, _ detail: String, id: String, change: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.select)
            change()
        } label: {
            MBRow(title: title, subtitle: detail) { Text("Change").mbText(.caption, color: MB.brass) }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
    }

    @ViewBuilder var signStep: some View {
        if let s = summary, let plan = s.plan {
            MBScroll(lazy: false) {
                FoundingTotalCard(plan: plan, currency: s.currency, name: shownName, monthly: s.monthly?.total, signature: $signature) { showDetails = true }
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
