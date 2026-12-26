import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierProfileRoute: Hashable, Identifiable {
    var good: String
    var sellerID: String
    var id: String { good + "|" + sellerID }
}

struct SupplierProfileScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var route: SupplierProfileRoute
    @State private var refusal: String?
    @State private var pending: PendingAction?
    @State private var more = false

    var body: some View {
        let good = GoodID(rawValue: route.good)
        if let e = store.engine, let co = e.state.company(companyID), let profile = e.supplierProfile(sellerID: route.sellerID, good: GoodID(rawValue: route.good)),
           let offer = e.supplierOffers(companyID: companyID, good: good).first(where: { (o: SupplierOffer) -> Bool in o.sellerID == route.sellerID }) {
            let cur: Currency = e.currency(for: co)
            let current: SupplierContractRow? = e.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }?.contracts.first
            let isCurrent: Bool = current?.sellerID == route.sellerID
            let goodName: String = e.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }?.name ?? route.good
            let average: Double? = GameEngine.averageSupplierPrice(e.supplierOffers(companyID: companyID, good: good))
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    SupplierHeaderBand(profile: profile, art: art(e, profile), mark: mark(e, profile), backdrop: LookKit.item(profile.backdropID), good: good, goodName: goodName)
                        .mbStagger(0)
                    who(profile).mbStagger(1)
                    record(profile, offer).mbStagger(2)
                    figures(offer, average: average, cur: cur).mbStagger(3)
                    delivery(e, good)
                    localOrImported(e, good)
                    PriceAgeLine()
                    Button(more ? "Show less" : "More about them") { withAnimation(MBMotion.enter) { more.toggle() } }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("supplier-more")
                    if more {
                        storySection(profile, e)
                        factsSection(profile)
                        trackSection(profile, offer)
                        termsSection(offer, cur)
                    }
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("supplier-profile")
            .safeAreaInset(edge: .bottom, spacing: 0) { bar(offer, good: goodName, isCurrent: isCurrent, current: current, cur: cur) }
            .mbScreen(title: profile.name, subtitle: co.name)
            .mbConfirm($pending)
        } else {
            MBEmptyState(drawing: .emptySupply, title: "This supplier is not selling right now.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .accessibilityIdentifier("empty-supplier-profile")
                .mbScreen(title: "Supplier")
        }
    }

    @ViewBuilder private func delivery(_ e: GameEngine, _ good: GoodID) -> some View {
        if let chosen = e.deliveryOptions(companyID: companyID, good: good, sellerID: route.sellerID).first(where: { (o: DeliveryOptionRead) -> Bool in o.chosen }) {
            NavigationLink { DeliverySpeedScreen(companyID: companyID, good: route.good, sellerID: route.sellerID).modifier(CompanyColours(companyID: companyID)) } label: {
                MBRow(title: "Delivery speed", subtitle: DeliveryWords.arrives(days: chosen.days), chevron: true) { Text(DeliveryWords.speed(chosen.speed)).mbText(.rowFigure) }
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("supplier-delivery-speed")
        }
    }

    @ViewBuilder private func localOrImported(_ e: GameEngine, _ good: GoodID) -> some View {
        if let local = e.localImport(companyID: companyID, good: good), local.importPrice != nil {
            NavigationLink { LocalImportScreen(companyID: companyID, good: route.good) } label: {
                MBRow(title: "Local or imported", subtitle: SupplierListModel.qualityLine(local, sellerID: route.sellerID) ?? (local.localPrice == nil ? "Only imports right now" : "Compare the two"), chevron: true)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("suppliers-local-import")
        }
    }

    private func who(_ p: SupplierProfile) -> some View {
        let place: String = [p.cityName, p.countryName].filter { !$0.isEmpty }.joined(separator: ", ")
        let line: String = p.source == .government ? p.name + ", always available" : [p.ownerName, place].filter { !$0.isEmpty }.joined(separator: ". ")
        return Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func record(_ p: SupplierProfile, _ o: SupplierOffer) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if o.history.isEmpty {
                Text(SupplierListModel.reliabilityText(o.reliability)).mbText(.caption, color: MB.inkSoft)
            } else {
                weeks(o.history)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func figures(_ o: SupplierOffer, average: Double?, cur: Currency) -> some View {
        let against: String = SupplierListModel.comparison(o.listedPrice, average: average) ?? "a unit"
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.xl) { priceFigure(o, against, cur); weekFigure(o, cur) }
            VStack(alignment: .leading, spacing: MB.Space.m) { priceFigure(o, against, cur); weekFigure(o, cur) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func priceFigure(_ o: SupplierOffer, _ against: String, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(SupplierListModel.priceText(o, cur)).mbText(.cardTitle)
            Text(against).mbText(.caption, color: MB.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func weekFigure(_ o: SupplierOffer, _ cur: Currency) -> some View {
        if o.weeklyOrder > 0 {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(MBMoneyFormat.price(o.listedPrice * Double(o.weeklyOrder), cur).text).mbText(.cardTitle)
                Text("a week for \(o.orderText)").mbText(.caption, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("supplier-weekly-cost")
        }
    }

    private func art(_ e: GameEngine, _ p: SupplierProfile) -> MBArtKey? {
        guard let id = p.companyID, let co = e.state.company(id) else { return nil }
        return TradeArt.crest(logoID: p.logoID, tradeID: co.type)
    }

    private func mark(_ e: GameEngine, _ p: SupplierProfile) -> EmblemSpec? {
        guard let id = p.companyID, let co = e.state.company(id) else { return nil }
        return e.businessMark(co)
    }

    @ViewBuilder private func storySection(_ p: SupplierProfile, _ e: GameEngine) -> some View {
        if p.source != .government && p.companyID != nil {
            MBCardSection("Company story") {
                VStack(spacing: MB.Space.xs) {
                    MBRow(title: "Owner") { Text(p.ownerName).mbText(.rowFigure) }
                    MBRow(title: "Based in") { Text(p.cityName + ", " + p.countryName).mbText(.rowFigure) }
                    MBRow(title: "Established", subtitle: SupplierListModel.ageText(establishedWeek: p.establishedWeek, week: e.state.week)) { Text(p.establishedDate).mbText(.rowFigure) }
                    MBRow(title: "Staff") { Text("\(p.staffCount)").mbText(.rowFigure) }
                    MBRow(title: "Locations") { Text("\(p.locationCount)").mbText(.rowFigure) }
                }
                if !p.milestones.isEmpty {
                    Text("Timeline").mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    VStack(spacing: MB.Space.xs) {
                        ForEach(Array(p.milestones.enumerated()), id: \.offset) { (_: Int, m: SupplierMilestone) in
                            MBRow(title: m.title) { Text(m.dateText).mbText(.caption, color: MB.inkSoft) }
                        }
                    }
                    .accessibilityIdentifier("supplier-milestones")
                }
            }
            .accessibilityIdentifier("supplier-story")
        } else if p.source == .government {
            MBCardSection("Company story") {
                Text("Government import steps in when no company can supply this. It is always available.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("supplier-story")
        }
    }

    @ViewBuilder private func factsSection(_ p: SupplierProfile) -> some View {
        if !p.funFacts.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Worth knowing").mbText(.overline, color: MB.inkFaint)
                ForEach(Array(p.funFacts.enumerated()), id: \.offset) { (_: Int, fact: String) in
                    Text(fact).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityIdentifier("supplier-facts")
        }
    }

    private func trackSection(_ p: SupplierProfile, _ o: SupplierOffer) -> some View {
        MBCardSection("Track record") {
            VStack(spacing: MB.Space.xs) {
                MBRow(title: "Reliability") { Text(SupplierListModel.reliabilityText(o.reliability)).mbText(.rowFigure) }
                MBRow(title: "Quality") { MBStarRow(rating: SupplierListModel.stars(quality: o.quality), size: 14, animated: false) }
                MBRow(title: "Clients") { Text(SupplierListModel.clientsText(count: o.clients, limit: o.clientLimit)).mbText(.rowFigure) }
                if let rating = p.track.rating, p.track.reviewCount > 0 {
                    MBRow(title: "Rating", subtitle: p.track.reviewCount == 1 ? "1 review" : "\(p.track.reviewCount) reviews") {
                        MBStarRow(rating: rating, size: 14, animated: false)
                    }
                }
                MBRow(title: "Weeks without a miss") { Text(SupplierListModel.missFreeText(p.track.missFreeWeeks)).mbText(.rowFigure) }
            }
        }
        .accessibilityIdentifier("supplier-track")
    }

    private func weeks(_ history: [SupplierWeekRecord]) -> some View {
        let late: Int = history.filter { !$0.onTime }.count
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.snug) {
                ForEach(history, id: \.week) { (w: SupplierWeekRecord) in
                    Circle()
                        .strokeBorder(w.onTime ? MB.gain : MB.caution, lineWidth: 2)
                        .background(Circle().fill(w.onTime ? MB.gain : Color.clear))
                        .frame(width: 10, height: 10)
                }
            }
            Text(late == 0 ? "On time every week shown" : late == 1 ? "Late 1 week" : "Late \(late) weeks")
                .mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last \(history.count) weeks, late \(late)")
        .accessibilityIdentifier("supplier-weeks")
    }

    private func termsSection(_ o: SupplierOffer, _ cur: Currency) -> some View {
        MBCardSection("Price and terms") {
            VStack(spacing: MB.Space.xs) {
                MBRow(title: "Price") { Text(SupplierListModel.priceText(o, cur)).mbText(.rowFigure, color: MB.inkBright) }
                MBRow(title: "Contract") { Text("Rolling").mbText(.rowFigure) }
                MBRow(title: "Notice") { Text("One week").mbText(.rowFigure) }
                MBRow(title: "Included", subtitle: SupplierWords.coverage(o)) { EmptyView() }
                if !o.isService {
                    MBRow(title: "Delivery") { Text(o.deliveryDays == 1 ? "1 day" : "\(o.deliveryDays) days").mbText(.rowFigure) }
                }
            }
        }
        .accessibilityIdentifier("supplier-terms")
    }

    private func bar(_ o: SupplierOffer, good: String, isCurrent: Bool, current: SupplierContractRow?, cur: Currency) -> some View {
        VStack(spacing: MB.Space.s) {
            if let refusal {
                Text(refusal).mbText(.caption, color: MB.caution).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("supplier-refusal")
            }
            if isCurrent, let current, let deal = store.engine?.supplyDealID(sellerID: route.sellerID) {
                Text(SupplierListModel.currentLabel(onNotice: false)).mbText(.cardTitle, color: MB.ink).accessibilityIdentifier("supplier-current")
                Text("It ends after the next delivery.").mbText(.caption, color: MB.inkSoft)
                Button("End this supplier") { confirmStop(deal, name: current.sellerName) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("supplier-cancel")
            } else if isCurrent, let current {
                if let weeks = current.noticeWeeksLeft {
                    Text(SupplierListModel.noticeLine(weeks: weeks)).mbText(.caption, color: MB.inkSoft).accessibilityIdentifier("supplier-notice")
                } else {
                    Text(SupplierListModel.currentLabel(onNotice: false)).mbText(.cardTitle, color: MB.ink).accessibilityIdentifier("supplier-current")
                    Text("One week's notice. Nothing else is charged.").mbText(.caption, color: MB.inkSoft)
                    Button("End this supplier") { confirmCancel(current) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("supplier-cancel")
                }
            } else {
                MBConfirmButton(title: SupplierListModel.buyLabel(good, isFull: o.isFull), doneTitle: "Signed", identifier: "supplier-sign") { sign(o) }
                    .direct()
                    .disabled(o.isFull)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(MBInk(MB.ground))
    }

    private func sign(_ o: SupplierOffer) {
        refusal = nil
        let id: Int = companyID
        let good = GoodID(rawValue: route.good)
        let seller: String = o.sellerID
        Task { @MainActor in
            if let why = await SupplierSigning.choose(store: store, companyID: id, good: good, sellerID: seller) {
                MBHaptics.play(.refuse)
                refusal = why
            } else {
                store.show("\(o.sellerName) is now your supplier.", tone: "good")
                dismiss()
            }
        }
    }

    private func confirmStop(_ deal: String, name: String) {
        pending = PendingAction(title: "End this supplier?", message: "\(name) delivers once more, then the deal ends.", button: "End this supplier", destructive: true) {
            Task { @MainActor in
                if let why = await GoodsDealsStore.shared.stop(store: store, deal: deal) { store.show(why, tone: "warn") }
            }
        }
    }

    private func confirmCancel(_ c: SupplierContractRow) {
        let id: Int = companyID
        let good = GoodID(rawValue: route.good)
        pending = PendingAction(title: "End this supplier?", message: "\(c.sellerName) keeps supplying for one more week. Nothing else is charged.", button: "End this supplier", destructive: true) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierCancel(companyID: id, good: good) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}

struct SupplierHeaderBand: View {
    var profile: SupplierProfile
    var art: MBArtKey?
    var mark: EmblemSpec?
    var backdrop: SeasonReward?
    var good: GoodID
    var goodName: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        HStack(alignment: .center, spacing: MB.Space.m) {
            logo
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(profile.name).mbText(.screenTitle, color: MB.inkBright).lineLimit(2).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
                if let tag = SupplierListModel.tag(profile.source) {
                    Text(tag).mbText(.caption, color: MB.ink)
                } else if !profile.tradeName.isEmpty {
                    Text(profile.tradeName + " \u{00B7} " + profile.cityName).mbText(.caption, color: MB.ink).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .background { Color.clear.overlay { picture }.allowsHitTesting(false) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("supplier-header")
        .mbOverPicture(backdrop != nil)
    }

    @ViewBuilder private var logo: some View {
        if profile.source == .government {
            SupplierGoodPicture(good: good, name: goodName, size: 48)
        } else {
            CompanyCrest(art: art, mark: mark, size: .s78, label: profile.name)
        }
    }

    private var picture: some View {
        ZStack {
            if let backdrop {
                BackdropStill(reward: backdrop, scrim: 0)
                    .saturation(0.9)
                    .brightness(-0.3)
                    .accessibilityHidden(true)
                MBTextScrim(edge: .leading, fade: MB.Space.xxl * 2)
            } else {
                Rectangle().fill(MBInk(MB.well))
            }
        }
    }
}
