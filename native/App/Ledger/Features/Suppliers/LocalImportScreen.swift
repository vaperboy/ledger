import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct LocalImportScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var good: String
    @State private var refusal: String?

    var body: some View {
        let id = GoodID(rawValue: good)
        if let e = store.engine, let co = e.state.company(companyID), let read = e.localImport(companyID: companyID, good: id),
           let row = e.supplierGoods(companyID: companyID).first(where: { (r: SupplierGoodRow) -> Bool in r.good == id }) {
            let cur: Currency = e.currency(for: co)
            let pack = Double(read.packUnits)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    HStack(spacing: MB.Space.s) {
                        card("Local", read.localSeller ?? "Nobody sells it here", id, row.name, chosen: read.localPrice != nil && (read.importExtra ?? 0) >= 0)
                        card("Imported", "From abroad", id, row.name, chosen: (read.importExtra ?? 0) < 0 || read.localPrice == nil)
                    }
                    table(read, name: row.name, cur: cur, pack: pack)
                    Text(verdict(read, cur: cur, pack: pack)).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("local-import-verdict")
                    if let refusal {
                        Text(refusal).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: MB.Space.s) {
                        if let seller = read.importSellerID {
                            Button("Buy imported") { buy(seller) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                                .accessibilityIdentifier("local-import-imported")
                        }
                        if let seller = read.localSellerID {
                            MBConfirmButton(title: "Buy local", doneTitle: "Signed", identifier: "local-import-local") { buy(seller) }
                                .direct()
                        }
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("local-import")
            .mbScreen(title: row.name, subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptySupply, title: "Nobody is selling this right now.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .mbScreen(title: "Local or imported")
        }
    }

    private func card(_ title: String, _ from: String, _ good: GoodID, _ name: String, chosen: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            SupplierGoodPicture(good: good, name: name, size: 96).frame(maxWidth: .infinity)
            Text(title).mbText(.name, color: MB.ink)
            Text(from).mbText(.caption, color: MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay(shape.strokeBorder(chosen ? MB.brass : Color.clear, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    private func table(_ r: LocalImportRead, name: String, cur: Currency, pack: Double) -> some View {
        let local: String = r.localPrice.map { (p: Double) -> String in DeliveryMoney.text(p * pack, cur) } ?? "none"
        let imported: String = r.importPrice == nil ? "none" : DeliveryMoney.text(r.goods * pack, cur)
        let has: Bool = r.localPrice != nil
        return VStack(spacing: 0) {
            line("\(name), per \(r.packName)", "Local", "Imported")
            line("Price", local, imported)
            line("Freight", has ? "in price" : "none", DeliveryMoney.text(r.freight * pack, cur))
            line("Customs", "none", DeliveryMoney.text(r.customs * pack, cur))
            line("Arrives in", has ? DeliveryWords.days(r.localDays) : "none", DeliveryWords.days(r.importDays))
            if r.qualityLoss > 0 {
                line("Quality points lost", "0", "\(Int(r.qualityLoss.rounded()))")
            }
            if r.localExtraSales > 0 {
                line("Extra sales a week", has ? "+" + DeliveryMoney.text(r.localExtraSales, cur) : "none", "none")
            }
            line("Your cost", r.localPrice.map { (p: Double) -> String in DeliveryMoney.text(p * pack, cur) } ?? "none",
                 r.importPrice.map { (p: Double) -> String in DeliveryMoney.text(p * pack, cur) } ?? "none", strong: true)
        }
        .accessibilityIdentifier("local-import-table")
    }

    private func line(_ label: String, _ a: String, _ b: String, strong: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.s) {
                Text(label).mbText(.caption, color: strong ? MB.ink : MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                Text(a).mbText(strong ? .cardTitle : .rowFigure, color: MB.ink).frame(maxWidth: .infinity, alignment: .trailing)
                Text(b).mbText(strong ? .cardTitle : .rowFigure, color: MB.ink).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.vertical, MB.Space.s)
            MBHairline()
        }
        .accessibilityElement(children: .combine)
    }

    private func verdict(_ r: LocalImportRead, cur: Currency, pack: Double) -> String {
        let better: String = r.qualityLoss > 0 ? " and customers like it better" : ""
        guard let extra = r.importExtra else { return r.localPrice == nil ? "Only imports can be had right now." : "Only local sellers have it right now." }
        let gap: String = DeliveryMoney.text(abs(extra) * pack, cur)
        if extra > 0 { return "Local costs \(gap) less per \(r.packName)\(better)." }
        if extra < 0 { return "Local costs \(gap) more per \(r.packName)\(better)." }
        return "Both cost the same\(better.isEmpty ? "" : ", and customers like local better")."
    }

    private func buy(_ seller: String) {
        refusal = nil
        let id: Int = companyID
        let item = GoodID(rawValue: good)
        let result: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in e.supplierChoose(companyID: id, good: item, sellerID: seller) }
        if case .refused(let why)? = result {
            MBHaptics.play(.refuse)
            refusal = why
        } else {
            store.show("Supplier chosen.", tone: "good")
            dismiss()
        }
    }
}
