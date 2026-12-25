import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct SupplierMoreScreen: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var good: String
    @State private var pending: PendingAction?

    var body: some View {
        let id = GoodID(rawValue: good)
        if let e = store.engine, let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            let row: SupplierGoodRow? = e.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == id }
            let name: String = row?.name ?? good
            let current: SupplierContractRow? = row?.contracts.first
            let offers: [SupplierOffer] = e.supplierOffers(companyID: companyID, good: id)
            let shown: Int = offers.first.map { SupplierListModel.shownUnits(weekly: $0.weeklyOrder, pack: $0.packUnits) } ?? 1
            let local: LocalImportRead? = e.localImport(companyID: companyID, good: id)
            let speed: DeliveryOptionRead? = current?.sellerID.flatMap { e.deliveryOptions(companyID: companyID, good: id, sellerID: $0).first { $0.chosen } }
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    MBArt(.file("prop.harbourwarehouse"), contentMode: .fit).frame(maxWidth: .infinity).frame(height: 160)
                    deal(current, name: name, unit: row?.unitName ?? "", shown: shown, cur: cur)
                    MBRowStack {
                        if let current { end(current, id) }
                        if let row, row.ownStock > 0, current?.isOwn != true {
                            Button { useOwn(id) } label: { MBRow(title: "Use my own", subtitle: "From your farms and factories", chevron: true) }
                                .buttonStyle(MBPressStyle())
                                .accessibilityIdentifier("suppliers-own-\(good)")
                        }
                        if let local, local.importPrice != nil {
                            NavigationLink { LocalImportScreen(companyID: companyID, good: good) } label: {
                                MBRow(title: "Local or imported", subtitle: SupplierListModel.qualityLine(local, sellerID: current?.sellerID) ?? (local.localPrice == nil ? "Only imports right now" : "Compare the two"), chevron: true)
                            }
                            .buttonStyle(MBPressStyle())
                            .accessibilityIdentifier("suppliers-local-import")
                        }
                        if let speed, let seller = current?.sellerID {
                            NavigationLink { DeliverySpeedScreen(companyID: companyID, good: good, sellerID: seller).modifier(CompanyColours(companyID: companyID)) } label: {
                                MBRow(title: "Delivery speed", subtitle: "\(DeliveryWords.speed(speed.speed)), \(DeliveryWords.days(speed.days))", chevron: true)
                            }
                            .buttonStyle(MBPressStyle())
                            .accessibilityIdentifier("suppliers-delivery-speed")
                        }
                        NavigationLink { WarehouseScreen().environment(\.mbCompanyBackdrop, nil).environment(\.mbPlaceGround, nil).environment(\.mbPlaceLook, nil) } label: {
                            MBRow(title: "Harbour warehouse", subtitle: "Cheaper imports for all your companies", chevron: true)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("suppliers-warehouse")
                        MBFeedbackRow(place: name)
                    }
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("supplier-more-page")
            .mbScreen(title: "More", subtitle: name)
            .environment(\.mbFeedbackBelow, true)
            .mbConfirm($pending)
        }
    }

    @ViewBuilder private func deal(_ c: SupplierContractRow?, name: String, unit: String, shown: Int, cur: Currency) -> some View {
        if let c {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Your deal: \(c.isOwn ? "your own production" : c.sellerName).").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                Text(c.isService ? "You pay as you use the hours." : "\(c.isOwn ? "Your production" : c.sellerName) brings your \(name.lowercased()).")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            MBFacts(facts: [
                MBFact(value: "\(c.unitsPerWeek) a week", label: c.isService ? "agreed" : "in each order", note: c.coverage >= 1 ? "all you need" : SupplierListModel.coverageLine(c.coverage), noteTone: c.coverage >= 1 ? MB.gain : MB.caution),
                MBFact(value: c.isOwn ? "At cost" : SupplierWords.money(c.priceAfterGroup * Double(shown), cur), label: "for " + SupplierListModel.amountWords(shown, unit: unit), note: "paid each time"),
                MBFact(value: c.groupRate > 0 ? Figures.percent(c.groupRate, decimals: 0) : "None", label: "group discount"),
            ])
        } else {
            Text("No deal yet.").mbText(.pageTitle)
        }
    }

    @ViewBuilder private func end(_ c: SupplierContractRow, _ id: GoodID) -> some View {
        if let weeks = c.noticeWeeksLeft {
            MBRow(title: "Ending", subtitle: SupplierListModel.noticeLine(weeks: weeks))
                .accessibilityIdentifier("supplier-notice")
        } else {
            Button { confirmEnd(c, id) } label: { MBRow(title: "End the deal", subtitle: c.isOwn ? "It stops at once" : "It still delivers for one more week", chevron: true) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("supplier-cancel")
        }
    }

    private func confirmEnd(_ c: SupplierContractRow, _ good: GoodID) {
        let id: Int = companyID
        let own: Bool = c.isOwn
        let message: String = own ? "Your own production stops supplying this business at once. Nothing is charged." : "\(c.sellerName) keeps supplying for one more week. Nothing else is charged."
        pending = PendingAction(title: "End this supplier?", message: message, button: "End this supplier", destructive: true) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in
                own ? e.supplierEnd(companyID: id, good: good, sellerID: nil) : e.supplierCancel(companyID: id, good: good)
            }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }

    private func useOwn(_ good: GoodID) {
        let id: Int = companyID
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierSetOwn(companyID: id, good: good) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("Your own production now supplies this.", tone: "good") }
    }
}
