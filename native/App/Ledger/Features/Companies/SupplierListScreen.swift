import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierNeedRoute: Hashable, Identifiable {
    var good: String
    var id: String { good }
}

struct SupplierListScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var need: SupplierNeedRoute
    @State private var opened: SupplierProfileRoute?
    @State private var pending: PendingAction?

    var body: some View {
        let good = GoodID(rawValue: need.good)
        if let e = store.engine, let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            let row: SupplierGoodRow? = e.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }
            let models: [SupplierRowModel] = SupplierListModel.rows(offers: e.supplierOffers(companyID: companyID, good: good), current: row?.contracts.first, cur: cur)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(row?.name ?? need.good).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("suppliers-need-title")
                    if models.isEmpty {
                        MBEmptyState.nothingYet(title: "Nobody is selling this right now.")
                            .accessibilityIdentifier("suppliers-empty")
                    } else {
                        VStack(spacing: MB.Space.s) {
                            ForEach(Array(models.enumerated()), id: \.element.id) { (i: Int, m: SupplierRowModel) in
                                card(m, good: good, name: row?.name ?? need.good).mbStagger(i)
                            }
                        }
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("suppliers-list")
            .mbScreen(title: "Suppliers", subtitle: co.name)
            .navigationDestination(item: $opened) { (r: SupplierProfileRoute) in SupplierProfileScreen(companyID: companyID, route: r) }
            .mbConfirm($pending)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .mbScreen(title: "Suppliers")
        }
    }

    private func card(_ m: SupplierRowModel, good: GoodID, name: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { opened = SupplierProfileRoute(good: need.good, sellerID: m.id) } label: { info(m, good: good, name: name) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("supplier-row-\(m.id)")
            action(m)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .opacity(m.isFull && !m.isCurrent ? 0.6 : 1)
    }

    private func info(_ m: SupplierRowModel, good: GoodID, name: String) -> some View {
        HStack(spacing: MB.Space.m) {
            logo(m, good: good, name: name)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(m.name).mbText(.name, color: MB.ink).lineLimit(2)
                HStack(spacing: MB.Space.s) {
                    MBStarRow(rating: m.stars, size: 12, animated: false)
                    if let tag = m.tag { Text(tag).mbText(.micro, color: MB.inkSoft) }
                }
                Text(m.priceText).mbText(.rowFigure, color: MB.inkBright).lineLimit(1)
            }
            Spacer(minLength: MB.Space.s)
            MBIconView(.chevron, size: 14, color: MB.inkFaint)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private func logo(_ m: SupplierRowModel, good: GoodID, name: String) -> some View {
        if m.source == .government {
            MBIconView(.building, size: 28, color: MB.brass).frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
        } else if let e = store.engine, let id = m.companyID, let co = e.state.company(id) {
            MBBusinessCrest(art: TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: co.type), mark: e.businessMark(co), size: .s44, label: m.name)
        } else {
            SupplierGoodPicture(good: good, name: name)
        }
    }

    @ViewBuilder private func action(_ m: SupplierRowModel) -> some View {
        if m.isCurrent {
            HStack(spacing: MB.Space.s) {
                if let weeks = m.noticeWeeksLeft {
                    MBStatusPill(text: SupplierListModel.noticeLine(weeks: weeks), state: .tight)
                } else {
                    MBStatusPill(text: SupplierListModel.currentLabel(onNotice: false), state: .ok)
                    Spacer(minLength: MB.Space.s)
                    Button("Cancel contract") { confirmCancel(m) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .fixedSize()
                        .accessibilityIdentifier("supplier-cancel-\(m.id)")
                }
            }
        } else {
            HStack {
                if m.isFull { MBStatusPill(text: "Full", state: .closed) }
                Spacer(minLength: MB.Space.s)
                Button("Sign contract") { sign(m) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .fixedSize()
                    .disabled(m.isFull)
                    .accessibilityIdentifier("supplier-sign-\(m.id)")
            }
        }
    }

    private func sign(_ m: SupplierRowModel) {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        let seller: String = m.id
        let result: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in e.supplierChoose(companyID: id, good: good, sellerID: seller) }
        if case .refused(let why)? = result {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        } else {
            store.show("\(m.name) is now your supplier.", tone: "good")
        }
    }

    private func confirmCancel(_ m: SupplierRowModel) {
        let id: Int = companyID
        let good = GoodID(rawValue: need.good)
        pending = PendingAction(title: "Cancel this contract?", message: "\(m.name) keeps supplying for one more week. Nothing else is charged.", button: "Cancel contract", destructive: true) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierCancel(companyID: id, good: good) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}
