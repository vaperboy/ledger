import SwiftUI
import Countries
import GameCore
import Businesses
import Simulation

struct SupplyContractPage: View {
    let lineID: Int
    let close: () -> Void
    @Environment(GameStore.self) private var store
    @State private var buyer = ""
    @State private var units: Double = 0
    @State private var price: Double = 0
    @State private var weeks: Double = 4
    @State private var signing = ContractSigning()
    @State private var stamped = false
    @State private var refusal: String?
    @State private var offer: SupplyContractRead?
    @State private var unit = ""
    @State private var name = ""

    var body: some View {
        PaperSignPage(title: "Supply contract", heading: name.isEmpty ? "Offer a contract" : "Supply \(name.lowercased())") {
            if let offer {
                terms(offer)
            } else {
                Text("There is nothing to offer on this line.").mbFace(14, 400, MB.ink, .title)
            }
        }
        .mbBack(close)
        .accessibilityIdentifier("supply-contract")
        .onAppear { load() }
    }

    private func load() {
        guard offer == nil, let found = store.engine?.supplyContractOffer(line: lineID), let factory = store.engine?.factoryLine(lineID) else { return }
        offer = found
        unit = factory.unit.title
        name = factory.line.outputName
        buyer = found.buyers.first ?? ""
        units = found.mostUnits
        price = (found.marketPrice * 100).rounded(.down) / 100
    }

    @ViewBuilder private func terms(_ offer: SupplyContractRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Buyer").mbFace(14, 600, MB.ink, .title)
            ForEach(offer.buyers, id: \.self) { (b: String) in
                MBChoiceRow(title: b, selected: b == buyer) { buyer = b }
                    .accessibilityIdentifier("supply-buyer-\(offer.buyers.firstIndex(of: b) ?? 0)")
            }
        }
        .disabled(signing.signed)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Each week").mbFace(14, 600, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $units, range: 1...max(1, offer.mostUnits), unit: unit, label: "Units each week")
                    .accessibilityIdentifier("supply-units")
            }
            HStack {
                Text("For").mbFace(14, 600, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $weeks, range: Double(ForwardSales.contractWeeks.lowerBound)...Double(ForwardSales.contractWeeks.upperBound), unit: "weeks", label: "Weeks")
                    .accessibilityIdentifier("supply-weeks")
            }
            HStack {
                Text("Price each").mbFace(14, 600, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
                Text(store.unitPrice(price)).mbFace(14, 700, MB.ink, .title)
            }
            MBSlider(value: $price, range: (offer.marketPrice * 0.5)...(offer.marketPrice * 1.1), step: max(0.01, offer.marketPrice / 100), marks: [], label: "Price each")
                .accessibilityIdentifier("supply-price")
        }
        .disabled(signing.signed)
        VStack(spacing: 0) {
            PaperRow(line: ContractRowLine("Market price today", store.unitPrice(offer.marketPrice)))
            PaperRow(line: ContractRowLine("Each delivery", store.compact(units.rounded(.down) * price)))
            PaperRow(line: ContractRowLine("Whole contract", store.compact(units.rounded(.down) * price * weeks.rounded())))
        }
        Text("You deliver every week from next week. A short delivery is fined \(Figures.percent(ForwardSales.shortFine, decimals: 0)) of what is missing.")
            .mbFace(14, 400, MB.ink, .title).fixedSize(horizontal: false, vertical: true)
        HStack(spacing: MB.Space.s) {
            Text("Draw your signature").mbFace(14, 600, MB.ink, .title)
            Spacer(minLength: MB.Space.s)
            Button("Start over") { signing.ink = SignatureInk() }
                .mbFace(13, 600, MB.brass)
                .frame(minHeight: MB.Space.touch)
                .disabled(signing.signed)
                .accessibilityIdentifier("supply-sign-clear")
        }
        if signing.signed {
            PaperSignature(ink: signing.ink)
                .overlay { if stamped { PaperStamp().mbSealLand(true) } }
        } else {
            MBSignaturePad(ink: $signing.ink)
                .mbPaperInk()
        }
        if let refusal {
            Text(refusal).mbFace(12, 600, MB.caution).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("supply-why-not")
        }
        Button("Sign and send the offer") { sign() }
            .buttonStyle(BuildButtonStyle())
            .disabled(!signing.canSign)
            .accessibilityIdentifier("supply-sign")
    }

    private func sign() {
        let line: Int = lineID
        let chosen: String = buyer
        let count: Double = units.rounded(.down)
        let each: Double = (price * 100).rounded() / 100
        let length: Int = Int(weeks.rounded())
        let heading: String = "Supply \(name.lowercased())"
        let company: Int = offer?.companyID ?? 0
        var why: String?
        let done: Bool? = signing.sign { () -> Bool? in
            let result: Result<Void, SupplyContractRefusal>? = store.act { (e: inout GameEngine) -> Result<Void, SupplyContractRefusal> in
                e.offerSupplyContract(line: line, buyer: chosen, units: count, price: each, weeks: length)
            }
            switch result {
            case .success?: return true
            case .failure(let refused)?:
                why = refused.message
                return nil
            case nil: return nil
            }
        }
        guard done == true else {
            refusal = why
            MBHaptics.play(.refuse)
            return
        }
        refusal = nil
        let ink: String = signing.ink.encoded
        store.act { (e: inout GameEngine) in
            e.keepSignedDeed(title: "Supply contract", heading: heading, party: chosen, amount: count * each * Double(length), key: "supply.\(company)", signature: ink)
        }
        MBSound.play(.signature)
        Task { @MainActor in
            await MBMotion.sleep(MBMotion.medium)
            stamped = true
            await MBMotion.sleep(MBMotion.sweep)
            store.show("\(chosen) signed for \(length) weeks.", tone: "good")
            close()
        }
    }
}
