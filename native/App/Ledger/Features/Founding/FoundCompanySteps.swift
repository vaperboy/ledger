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
}

struct ShopFront: View {
    var name: String
    var colour: String
    var sign: String
    var tradeID: String = ""
    var premisesKey: String = "shop-small"
    var height: CGFloat = 220

    var body: some View {
        VStack(spacing: MB.Space.s) {
            picture
            CompanySign(name: name, logoID: "", tradeID: tradeID, hue: colour, mark: "", style: SignStyle(rawValue: sign) ?? .board, lettering: .clean)
        }
    }

    @ViewBuilder private var picture: some View {
        let art: MBArtKey = .cell(sheet: "premises", cell: premisesKey)
        if tradeID.isEmpty {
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

    var sizes: [OpeningSize] {
        var out: [OpeningSize] = [.standard]
        if stock { out.insert(.small, at: 0) }
        if team || equipment { out.append(.all) }
        return out.count > 1 ? out : []
    }

    static func summary(team: Int, stock: SetupChoices.Stock, hasStock: Bool, extra: Bool) -> String {
        var words: [String] = [team == 0 ? "You do the work yourself." : "\(team) \(team == 1 ? "person works" : "people work") with you."]
        if hasStock { words.append(stock == .full ? "Opening goods included." : stock == .half ? "Half the goods included." : "No goods yet.") }
        if extra { words.append("Extra equipment included.") }
        return words.joined(separator: " ")
    }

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
                    .overlay(alignment: .bottomTrailing) { TradeTilePicture(trade: choice.id, width: 72, height: 72).padding(MB.Space.s) }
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
                                Capsule().fill(MBInk(MB.well))
                                Capsule().fill(c.room > 0 ? MB.gain : MB.caution).frame(width: g.size.width * c.share)
                            }
                        }
                        .frame(height: 6)
                        Text(c.room > 0 ? "Room for \(c.room.whole) more" : "No room for more just now").mbText(.caption, color: MB.inkSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                if LaterFeatures.offers(.franchise) && s.brands > 0 {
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
                SalesChannelPicker(tradeID: draft.tradeID, channel: Binding(get: { draft.choices.channel ?? .consumers }, set: { draft.choices.channel = $0 }))
                switch plan.premisesKind {
                case .place:
                    placeList(plan, s.currency)
                case .home:
                    CityPageHeading(title: "You start at home", text: "No rent and no deposit. You can move to a place of your own later.")
                case .none:
                    CityPageHeading(title: "No place needed", text: "This trade has no rent to pay.")
                }
                FoundingInAll(plan: plan, currency: s.currency)
            }
        } else {
            waiting
        }
    }

    var lookStep: some View {
        let asksForSign: Bool = ShopLook.asksForSign(trade?.premisesKind)
        return MBScroll {
            if asksForSign { shopSign } else { companyCard }
        }
    }

    private var chosenSign: String { draft.choices.sign.isEmpty ? ShopLook.signs[0] : draft.choices.sign }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(ShopLook.asksForSign(trade?.premisesKind) ? "Name on the sign" : "Name").mbText(.name)
            MBField(text: $draft.name, placeholder: suggestedName).accessibilityIdentifier("new-company-name")
            if NameFilter.isBlocked(draft.name) { Text("That name is not allowed.").mbText(.caption, color: MB.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var shopSign: some View {
        let premisesKey: String = summary?.trades.first { $0.id == draft.tradeID }?.premisesKey ?? "shop-small"
        CityPageHeading(title: "Hang up your sign", text: pickedPlaceName.map { "You picked \($0). It is yours when you sign." } ?? "This is how everybody sees it.")
        ShopFront(name: shownName, colour: draft.choices.colour, sign: chosenSign, tradeID: draft.tradeID, premisesKey: premisesKey)
        nameField
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Kind of sign").mbText(.name)
            HStack(spacing: MB.Space.s) {
                ForEach(ShopLook.signs, id: \.self) { (id: String) in signChoice(id) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func signChoice(_ id: String) -> some View {
        let chosen: Bool = chosenSign == id
        return Button {
            MBHaptics.play(.select)
            draft.choices.sign = id
        } label: {
            VStack(spacing: MB.Space.xs) {
                CompanySign(name: shownName, logoID: "", tradeID: draft.tradeID, hue: draft.choices.colour, mark: "", style: SignStyle(rawValue: id) ?? .board, lettering: .clean)
                    .scaleEffect(0.5)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .clipped()
                    .accessibilityHidden(true)
                Text(ShopLook.signTitle(id)).mbText(.caption, color: chosen ? MB.ink : MB.inkSoft)
            }
            .padding(MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(chosen ? MB.selectedEdge : MB.hair, lineWidth: chosen ? 1.5 : MB.Stroke.hair) }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("shop-sign-\(id)")
    }

    var pickedPlaceName: String? {
        guard let plan = summary?.plan, plan.premisesKind == .place, let pick = draft.pick else { return nil }
        return pick.place?.address ?? plan.options.first { $0.index == pick.listingIndex }?.name
    }

    var backdropChoices: [String] {
        guard let e = store.engine else { return [""] }
        let owned: [SeasonReward] = BannerChoices.owned(ownedIDs: LookKit.ownedLooks(level: e.playerLevel.level))
        return [""] + owned.filter { $0.kind == .backdrop }.map(\.id)
    }

    @ViewBuilder private var companyCard: some View {
        let city: String = summary?.cityName ?? ""
        let choices: [String] = backdropChoices
        CityPageHeading(title: "This is how everybody sees it", text: "The backdrop gives the company its colours.")
        VStack(spacing: 0) {
            CompanyBackdrop(backdropID: draft.choices.backdrop, tradeID: draft.tradeID)
                .frame(height: 150)
                .frame(maxWidth: .infinity)
                .clipped()
                .accessibilityHidden(true)
            HStack(spacing: MB.Space.m) {
                LogoTile(logoID: "", tradeID: draft.tradeID, hue: draft.choices.colour, mark: "", size: 52)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(shownName).mbText(.cardTitle).lineLimit(2).minimumScaleFactor(0.7)
                    Text("\(trade?.name ?? "") in \(city)").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.m)
        }
        .background(MBInk(MB.well))
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        nameField
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack {
                Text("Backdrop").mbText(.name)
                Spacer(minLength: MB.Space.s)
                if choices.count > 4 {
                    Button("See all") { showBackdrops = true }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("backdrop-all")
                }
            }
            HStack(spacing: MB.Space.s) {
                ForEach(Array(choices.prefix(4).enumerated()), id: \.element) { (i: Int, id: String) in backdropThumb(i, id) }
                ForEach(0..<max(0, 4 - choices.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func backdropThumb(_ i: Int, _ id: String) -> some View {
        let chosen: Bool = draft.choices.backdrop == id
        let title: String = id.isEmpty ? "Your trade" : LookKit.item(id)?.title ?? "Backdrop \(i + 1)"
        return Button {
            MBHaptics.play(.select)
            draft.choices.backdrop = id
            showBackdrops = false
        } label: {
            VStack(spacing: MB.Space.xxs) {
            CompanyBackdrop(backdropID: id, tradeID: draft.tradeID, still: true)
                .frame(height: 56)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(chosen ? MB.selectedEdge : MB.hair, lineWidth: chosen ? 2 : MB.Stroke.hair) }
                Text(title).mbText(.caption, color: chosen ? MB.ink : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(id.isEmpty ? "Your trade's picture" : title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("backdrop-\(i)")
    }

    var backdropSheet: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.s), GridItem(.flexible(), spacing: MB.Space.s)], spacing: MB.Space.s) {
            ForEach(Array(backdropChoices.enumerated()), id: \.element) { (i: Int, id: String) in backdropThumb(i, id) }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
    }

    @ViewBuilder var readyStep: some View {
        if let s = summary, let plan = s.plan, trade != nil {
            let options = OpeningOptions(plan)
            MBScroll(lazy: false) {
                if signature.isReal {
                    CityPageHeading(title: "Signed and ready to open", text: "Open the doors when you like.")
                } else {
                    CityPageHeading(title: "You can open today")
                }
                if !options.sizes.isEmpty { openingSizes(options) }
                if options.any { partsRow(plan, options) }
                FoundingTotalCard(plan: plan, currency: s.currency, name: shownName, what: whatLine, tradeID: draft.tradeID, hue: draft.choices.colour,
                                  monthly: s.monthly?.total, papers: s.papers, signature: signature,
                                  onDetails: { showDetails = true }, onPapers: { showPapers = true })
            }
        } else {
            waiting
        }
    }

    private var whatLine: String {
        let customers: String = (draft.choices.channel ?? .consumers).title.lowercased()
        let home: String = summary?.plan?.premisesKind == .home ? " from home" : ""
        let place: String = summary?.plan.flatMap { (p: NewCompanyPlan) -> String? in p.premisesKind == .place ? ". " + premisesText(p) : nil } ?? ""
        return "\(trade?.name ?? "")\(home), for \(customers)\(place)"
    }

    private func openingSizes(_ options: OpeningOptions) -> some View {
        let chosen: OpeningSize? = options.sizes.first { (size: OpeningSize) -> Bool in
            var t = draft.choices
            size.apply(&t)
            return t == draft.choices
        }
        let items: [String] = options.sizes.map(\.rawValue) + (chosen == nil ? ["own"] : [])
        return MBSegmented(selection: Binding(get: { chosen?.rawValue ?? "own" }, set: { OpeningSize(rawValue: $0)?.apply(&draft.choices) }),
                           items: items, title: { OpeningSize(rawValue: $0)?.title ?? "Yours" }, style: .tabs, label: "How big to open",
                           identifier: { "opening-size-" + $0 })
    }

    private func partsRow(_ plan: NewCompanyPlan, _ options: OpeningOptions) -> some View {
        let full: Bool = draft.choices.team == .standard
        let heads: Int = full ? plan.estimate.heads : plan.estimate.coreHeads
        return Button {
            MBHaptics.play(.tick)
            showParts = true
        } label: {
            MBRow(title: "Change parts", subtitle: OpeningOptions.summary(team: heads, stock: draft.choices.stock, hasStock: options.stock, extra: draft.choices.optionalEquipment && options.equipment), chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("opening-parts")
    }

    @ViewBuilder var partsSheet: some View {
        if let s = summary, let plan = s.plan {
            let options = OpeningOptions(plan)
            let later: Bool = plan.firstRun == nil
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CityPageHeading(title: "Build your own start", text: "Change any part. The price follows.")
                if options.team {
                    part("Who does the work?", cost: draft.choices.team == .standard
                         ? "+" + short(max(0, plan.estimate.firstPayroll - plan.estimate.minimumPayroll)) + " a month" : "no extra cost") {
                        MBSegmented(selection: Binding(get: { draft.choices.team == .standard }, set: { draft.choices.team = $0 ? .standard : .minimum }),
                                    items: [false, true], title: { full in
                                        let n: Int = full ? plan.estimate.heads : plan.estimate.coreHeads
                                        return n == 0 ? "Only you" : "\(n) \(n == 1 ? "person" : "people")"
                                    }, label: "Team", identifier: { "opening-team-\($0)" })
                        Text(OpeningOptions.teamLine(heads: draft.choices.team == .standard ? plan.estimate.heads : plan.estimate.coreHeads,
                                                     monthly: short(draft.choices.team == .standard ? plan.estimate.firstPayroll : plan.estimate.minimumPayroll),
                                                     hiredLater: draft.choices.team == .standard && later))
                            .mbText(.caption, color: MB.inkSoft)
                    }
                }
                if options.equipment {
                    part("Extra equipment", cost: short(draft.choices.optionalEquipment ? options.equipmentCost : 0) + " now") {
                        MBSegmented(selection: $draft.choices.optionalEquipment, items: [false, true], title: { $0 ? "Buy it now" : "Later" },
                                    label: "Extra equipment", identifier: { "opening-equipment-\($0)" })
                        Text(equipmentNames(plan) + ", " + short(options.equipmentCost)).mbText(.caption, color: MB.inkSoft)
                    }
                }
                if options.stock {
                    part("Opening goods", cost: short(plan.lines.first { $0.id == "stock" }?.amount ?? 0)) {
                        MBSegmented(selection: $draft.choices.stock, items: [SetupChoices.Stock.full, .half, .none],
                                    title: { $0 == .full ? "All" : $0 == .half ? "Half" : "None" }, label: "Opening goods", identifier: { "opening-stock-\($0)" })
                        Text(OpeningOptions.stockLine(draft.choices.stock, amount: short(plan.lines.first { $0.id == "stock" }?.amount ?? 0))).mbText(.caption, color: MB.inkSoft)
                    }
                }
                HStack(alignment: .top, spacing: MB.Space.m) {
                    fact(short(plan.payToday), "you pay now")
                    if let m = s.monthly { fact(short(m.total), "each month") }
                    fact(blockedReason == nil ? "Today" : "Not yet", "you can open")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                Button("Use these choices") { showParts = false }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("opening-parts-done")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.l)
        }
    }

    private func equipmentNames(_ plan: NewCompanyPlan) -> String {
        let note: String = (plan.lines + plan.notChosen).first { $0.id == "optEq" }?.note ?? ""
        return note.isEmpty ? "Extra equipment" : note
    }

    private func part<C: View>(_ title: String, cost: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(cost).mbText(.caption, color: MB.inkSoft)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder var papersSheet: some View {
        if let s = summary {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                CityPageHeading(title: "Sent with your signature", text: "You do nothing else.")
                ForEach(s.papers) { (paper: SignedPaper) in
                    MBRow(title: paper.name, subtitle: paper.note.isEmpty ? "Free" : paper.note)
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.l)
        }
    }
}
