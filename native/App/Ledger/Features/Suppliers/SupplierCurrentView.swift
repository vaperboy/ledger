import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct SupplierCurrentView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var good: String
    var profile: SupplierProfile
    var offer: SupplierOffer
    var contract: SupplierContractRow
    var goodName: String
    @State private var pending: PendingAction?

    private var goodID: GoodID { GoodID(rawValue: good) }

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    header(e)
                    goodCard(e, co)
                    SupplyMarketCard(good: goodID, paid: contract.unitPrice, buying: true)
                    facts(e, co)
                    VStack(spacing: 0) {
                        delivery(e)
                        localOrImported(e)
                    }
                    PriceAgeLine()
                    end
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("supplier-profile")
            .mbScreen(title: "Supply deal", subtitle: co.name)
            .mbConfirm($pending)
        }
    }

    private func header(_ e: GameEngine) -> some View {
        let place: String = [profile.cityName, profile.countryName].filter { !$0.isEmpty }.joined(separator: ", ")
        let who: String = profile.source == .government ? ["Government", place].filter { !$0.isEmpty }.joined(separator: ", ")
            : [profile.ownerName, place].filter { !$0.isEmpty }.joined(separator: ", ")
        return HStack(spacing: MB.Space.m) {
            logo(e)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(profile.name).mbText(.screenTitle, color: MB.inkBright).lineLimit(2).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
                Text(who).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("supplier-header")
    }

    @ViewBuilder private func logo(_ e: GameEngine) -> some View {
        if let id = profile.companyID, let co = e.state.company(id) {
            CompanyCrest(art: TradeArt.crest(logoID: profile.logoID, tradeID: co.type), mark: e.businessMark(co), size: .s44, label: profile.name)
        } else {
            SupplierGoodPicture(good: goodID, name: goodName, size: 56)
        }
    }

    private func goodCard(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let price: String = contract.isOwn ? "At cost, from your own production"
            : SupplierWords.money(contract.unitPrice, cur) + " " + SupplierListModel.perUnit(e.goodUnit(goodID))
        return HStack(spacing: MB.Space.m) {
            SupplierGoodPicture(good: goodID, name: goodName, size: 84)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(contract.amountText) \(goodName.lowercased())").mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                Text("Every week").mbText(.body, color: MB.ink)
                Text(price).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    private func facts(_ e: GameEngine, _ co: Company) -> some View {
        let late: Int = offer.history.filter { !$0.onTime }.count
        let record: String = offer.history.isEmpty ? "No deliveries yet" : late == 0 ? "\(offer.history.count) weeks, all on time" : "Late \(late) of \(offer.history.count) weeks"
        let how: String = contract.isService ? "Paid as used" : (e.supplyOutlook(companyID: co.id)?.byHand ?? false) ? "You order the goods yourself" : "Your manager orders from them"
        let ends: String = contract.noticeWeeksLeft.map { SupplierListModel.noticeLine(weeks: $0) } ?? (contract.isOwn ? "Runs until you stop it" : "Runs until you end it")
        return MBRowStack {
            MBRow(title: how, leading: { MBIconView(.check, size: 18, color: MB.brass) }, trailing: { EmptyView() })
            MBRow(title: record, leading: { MBIconView(.truck, size: 18, color: MB.brass) }, trailing: { EmptyView() })
                .accessibilityIdentifier("supplier-weeks")
            MBRow(title: ends, subtitle: contract.noticeWeeksLeft == nil && !contract.isOwn ? "One week's notice" : nil,
                  leading: { MBIconView(.document, size: 18, color: MB.brass) }, trailing: { EmptyView() })
        }
    }

    @ViewBuilder private func delivery(_ e: GameEngine) -> some View {
        if let chosen = e.deliveryOptions(companyID: companyID, good: goodID, sellerID: offer.sellerID).first(where: { (o: DeliveryOptionRead) -> Bool in o.chosen }) {
            NavigationLink { DeliverySpeedScreen(companyID: companyID, good: good, sellerID: offer.sellerID).modifier(CompanyColours(companyID: companyID)) } label: {
                MBRow(title: "Delivery speed", subtitle: DeliveryWords.arrives(days: chosen.days), chevron: true) { Text(DeliveryWords.speed(chosen.speed)).mbText(.rowFigure) }
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("supplier-delivery-speed")
        }
    }

    @ViewBuilder private func localOrImported(_ e: GameEngine) -> some View {
        if let local = e.localImport(companyID: companyID, good: goodID), local.importPrice != nil {
            NavigationLink { LocalImportScreen(companyID: companyID, good: good) } label: {
                MBRow(title: "Local or imported", subtitle: SupplierListModel.qualityLine(local, sellerID: offer.sellerID) ?? (local.localPrice == nil ? "Only imports right now" : "Compare the two"), chevron: true)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("suppliers-local-import")
        }
    }

    @ViewBuilder private var end: some View {
        if contract.noticeWeeksLeft == nil {
            Button { confirmEnd() } label: { Text(contract.isOwn ? "Stop using my own" : "End the deal").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("supplier-cancel")
        }
    }

    private func confirmEnd() {
        let id: Int = companyID
        let good: GoodID = goodID
        let own: Bool = contract.isOwn
        let name: String = contract.sellerName
        pending = PendingAction(title: own ? "Stop using your own?" : "End the deal?",
                                message: own ? "It stops at once." : "\(name) keeps supplying for one more week. Nothing else is charged.",
                                button: own ? "Stop" : "End the deal", destructive: true) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in
                own ? e.supplierEnd(companyID: id, good: good, sellerID: nil) : e.supplierCancel(companyID: id, good: good)
            }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}
