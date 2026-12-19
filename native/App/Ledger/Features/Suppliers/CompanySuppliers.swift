import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct CompanySuppliers: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var opened: SupplierNeedRoute?
    @State private var pending: PendingAction?

    var body: some View {
        Group {
            if !store.levelOpen(.suppliers) {
                LevelLockCard(feature: .suppliers)
            } else {
                content
            }
        }
        .mbConfirm($pending)
    }

    @ViewBuilder private var content: some View {
        let rows: [SupplierGoodRow] = engine.supplierGoods(companyID: company.id)
        let cur: Currency = engine.currency(for: company)
        if rows.isEmpty {
            MBEmptyState(drawing: .emptySupply, title: "This business does not need a supplier.")
                .mbCard()
                .accessibilityIdentifier("empty-supply")
        } else {
            let open: [SupplierGoodRow] = rows.filter { (r: SupplierGoodRow) -> Bool in !r.isCovered }
            let supplied: [SupplierGoodRow] = rows.filter { (r: SupplierGoodRow) -> Bool in r.isCovered }
            VStack(alignment: .leading, spacing: MB.Space.l) {
                header(open.count)
                section("Needs a supplier", open, cur)
                section("Supplied", supplied, cur)
            }
            .navigationDestination(item: $opened) { (r: SupplierNeedRoute) in SupplierListScreen(companyID: company.id, need: r) }
        }
    }

    private func header(_ open: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(open == 0 ? "Every need has a supplier." : open == 1 ? "One need has no supplier." : "\(open) needs have no supplier.")
                .mbText(.cardTitle)
            Text("Each need comes from one supplier you pick, on a rolling contract at the price that supplier set. Businesses buying together get a group discount.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func section(_ title: String, _ rows: [SupplierGoodRow], _ cur: Currency) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(title).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                MBRowStack {
                    ForEach(rows) { (row: SupplierGoodRow) in goodRow(row, cur) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func goodRow(_ row: SupplierGoodRow, _ cur: Currency) -> some View {
        let hasOwn: Bool = row.contracts.contains { (c: SupplierContractRow) -> Bool in c.isOwn }
        let first: SupplierContractRow? = row.contracts.first
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button { opened = SupplierNeedRoute(good: row.good.rawValue) } label: {
                MBRow(title: row.name, subtitle: rowSubtitle(row, first), chevron: true, leading: {
                    SupplierGoodPicture(good: row.good, name: row.name)
                }, trailing: {
                    VStack(alignment: .trailing, spacing: MB.Space.xs) {
                        if let first {
                            Text(first.isOwn ? "At cost" : SupplierWords.perPack(first.priceAfterGroup, packUnits: row.packUnits, packName: row.packName, cur))
                                .mbText(.rowFigure, color: MB.inkBright)
                                .lineLimit(1)
                        }
                        MBStatusPill(text: row.isCovered ? "Supplied" : "No supplier", state: row.isCovered ? .ok : .bad)
                    }
                })
            }
            .buttonStyle(MBPressStyle())
            .accessibilityHint("Shows the suppliers for this need")
            .accessibilityIdentifier("suppliers-choose-\(row.good.rawValue)")
            ForEach(row.contracts) { (c: SupplierContractRow) in contractLine(c, row, cur) }
            if row.ownStock > 0 && !hasOwn {
                Button("Use my own") { useOwn(row) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .padding(.leading, MBRowMetrics.separatorInset)
                    .accessibilityIdentifier("suppliers-own-\(row.good.rawValue)")
            }
        }
        .padding(.bottom, MB.Space.s)
    }

    private func rowSubtitle(_ row: SupplierGoodRow, _ first: SupplierContractRow?) -> String {
        let use: String = "Uses about \(row.weeklyUnits) \(row.unitName) a week \u{00B7} \(row.onHand) in stock"
        guard let first else { return use }
        return (first.isOwn ? "Your own farms and factories" : first.sellerName) + " \u{00B7} " + use
    }

    private func contractLine(_ c: SupplierContractRow, _ row: SupplierGoodRow, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(contractNote(c))
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if c.groupRate > 0 {
                    Text("Group discount \(Int((c.groupRate * 100).rounded())) percent").mbText(.caption, color: MB.gain)
                }
                Spacer(minLength: MB.Space.s)
                if let weeks = c.noticeWeeksLeft {
                    Text(SupplierListModel.noticeLine(weeks: weeks)).mbText(.caption, color: MB.caution)
                        .accessibilityIdentifier("suppliers-notice-\(c.id)")
                } else {
                    Button("Cancel contract") { confirmCancel(c, row, cur) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("suppliers-cancel-\(c.id)")
                }
            }
        }
        .padding(.leading, MBRowMetrics.separatorInset)
    }

    private func contractNote(_ c: SupplierContractRow) -> String {
        let cover: String = c.coverage >= 1 ? "Covers the whole weekly need" : "Covers \(Int((c.coverage * 100).rounded())) percent of the weekly need"
        if c.isOwn { return "Takes what your buildings hold \u{00B7} \(c.unitsPerWeek) a week \u{00B7} \(cover)" }
        return "\(c.unitsPerWeek) a week \u{00B7} \(cover) \u{00B7} paid when ordered"
    }

    private func useOwn(_ row: SupplierGoodRow) {
        let id: Int = company.id
        let good: GoodID = row.good
        let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierSetOwn(companyID: id, good: good) }
        if case .refused(let why)? = result { store.show(why, tone: "warn") } else { store.show("Your own production now supplies this.", tone: "good") }
    }

    private func confirmCancel(_ c: SupplierContractRow, _ row: SupplierGoodRow, _ cur: Currency) {
        let id: Int = company.id
        let good: GoodID = row.good
        pending = PendingAction(title: "Cancel this contract?", message: "\(c.sellerName) keeps supplying for one more week. Nothing else is charged.", button: "Cancel contract", destructive: true, amount: nil, currency: cur) {
            let result: SupplierResult? = store.act { (e: inout GameEngine) -> SupplierResult in e.supplierCancel(companyID: id, good: good) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}
