import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct ChainSupplyTerms: Identifiable, Hashable {
    var companyID: Int
    var good: GoodID
    var buyerName: String
    var goodName: String
    var deal: ChainDealRead
    var id: String { "\(companyID)-\(good.rawValue)-\(deal.sellerID)" }

    static func == (a: ChainSupplyTerms, b: ChainSupplyTerms) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var weekly: String { "\(deal.weeklyUnits) \(deal.unitName)" }
    var weeklyMoney: Double { Double(deal.weeklyUnits) * deal.unitPrice }

    func rows(money: (Double) -> String, unit: (Double) -> String) -> [ContractRowLine] {
        [ContractRowLine("Each week", weekly + " of " + goodName.lowercased()),
         ContractRowLine("Price today", unit(deal.unitPrice) + " each, plus delivery"),
         ContractRowLine("About, each week", money(weeklyMoney)),
         ContractRowLine("You pay today", money(0)),
         ContractRowLine("For", Figures.counted(SupplierRules.termWeeks, "week", "weeks"))]
    }

    var clauses: [ContractClause] {
        [ContractClause(lead: "Every week", text: "\(deal.sellerName) sends \(weekly) to \(buyerName)."),
         ContractClause(lead: "You pay", text: "for each delivery, at the price \(deal.sellerName) asks on that day."),
         ContractClause(lead: "It renews", text: "after \(Figures.counted(SupplierRules.termWeeks, "week", "weeks")) on the same terms."),
         ContractClause(lead: "To stop,", text: "give \(Figures.counted(SupplierRules.noticeWeeks, "week's", "weeks'")) notice.")]
    }
}

struct ChainSupplyContractPage: View {
    let terms: ChainSupplyTerms
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var signing = ContractSigning()
    @State private var stamped = false

    var body: some View {
        PaperSignPage(title: "Supply contract", heading: "Weekly supply of \(terms.goodName.lowercased())") {
            (Text("Between ") + Text(terms.deal.sellerName).bold() + Text(", the supplier, and ") + Text(terms.buyerName).bold() + Text(", the buyer."))
                .mbFace(14, 400, MB.ink, .title)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(terms.rows(money: { (v: Double) -> String in store.amount(v) }, unit: { (v: Double) -> String in store.unitPrice(v) })) { (l: ContractRowLine) in
                    PaperRow(line: l)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chain-contract-terms")
            ForEach(Array(terms.clauses.enumerated()), id: \.element.id) { (index: Int, clause: ContractClause) in
                PaperClause(number: index + 1, clause: clause)
            }
            HStack(spacing: MB.Space.s) {
                Text("Draw your signature").mbFace(14, 600, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
                Button("Start over") { signing.ink = SignatureInk() }
                    .mbFace(13, 600, MB.brass)
                    .frame(minHeight: MB.Space.touch)
                    .disabled(signing.signed)
                    .accessibilityIdentifier("chain-contract-clear")
            }
            if signing.signed {
                PaperSignature(ink: signing.ink)
                    .overlay { if stamped { PaperStamp().mbSealLand(true) } }
                    .accessibilityIdentifier("chain-contract-stamped")
            } else {
                MBSignaturePad(ink: $signing.ink)
                    .mbPaperInk()
            }
            Button("Sign the contract") { sign() }
                .buttonStyle(BuildButtonStyle())
                .disabled(!signing.canSign)
                .accessibilityIdentifier("chain-contract-sign")
        }
    }

    private func sign() {
        var refusal: String?
        let row: SupplierContractRow? = signing.sign { () -> SupplierContractRow? in
            let choice: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in
                e.supplierChoose(companyID: terms.companyID, good: terms.good, sellerID: terms.deal.sellerID)
            }
            switch choice {
            case .signed(let row)?: return row
            case .refused(let why)?: refusal = why; return nil
            case nil: return nil
            }
        }
        guard row != nil else {
            if let refusal {
                MBHaptics.play(.refuse)
                store.show(refusal, tone: "warn")
            }
            return
        }
        MBSound.play(.signature)
        Task { @MainActor in
            await MBMotion.sleep(MBMotion.medium)
            stamped = true
            await MBMotion.sleep(MBMotion.sweep)
            MBHaptics.play(.sealThud)
            store.show("\(terms.deal.sellerName) now sends it every week.", tone: "good")
            dismiss()
        }
    }
}
