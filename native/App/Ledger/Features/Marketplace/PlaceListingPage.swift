import SwiftUI
import GameCore
import Countries
import PlayerMarket
import Simulation

enum LeaseTermChoice: Int, CaseIterable, Hashable {
    case half = 6, one = 12, two = 24, three = 36

    var title: String { self == .half ? "6 months" : String(rawValue) }
}

extension TradeListingEditor {
    var dealtPlace: AssetRef? {
        switch target {
        case .property(let ref), .place(let ref): return ref
        case .good, .machine, .business: return nil
        }
    }

    var placeGone: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            PlaceHeadline(title: "That is no longer yours to sell.")
            Button("Close") { popupClose?() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("trade-gone-close")
        }
        .mbSheetTitle("Sell it")
    }

    func placeDeal(_ spec: TradeEditorSpec, ref: AssetRef) -> some View {
        let range: ClosedRange<Double> = bounds(spec)
        let each: Double = min(max(price ?? spec.band.referencePrice, range.lowerBound), range.upperBound)
        let unreached: Bool = refusal == CityWords.unreachable
        let blocked: Bool = spec.block != nil && !unreached
        let fee: Double = spec.isRent ? 0 : (store.engine?.marketSaleFee(on: each) ?? 0)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            MarketThingHead(source: photo, icon: .building, place: PlacePictureKey.asset(ref), title: spec.title, lines: [spec.detail])
            if unreached { MBEmptyState.error(title: CityWords.unreachable, retry: { refusal = nil; submit(spec, each: each, count: 1) }) }
            if blocked {
                placeBlocked(spec, ref: ref)
            } else {
                placeAsk(spec, each: each, range: range)
                if spec.isRent { placeTerm(spec) }
                marketStrip(spec, each: each)
                placeFigures(spec, each: each, fee: fee)
                if let reason = unreached ? nil : refusal {
                    Text(reason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("trade-why-not")
                }
                placeLength(spec)
            }
        }
        .mbSheetTitle(spec.isRent ? "Let it out" : "Sell it")
        .mbSheetFooter(when: !blocked) {
            Button(sending ? "Listing..." : (spec.isRent ? "List for \(store.unitPrice(each)) a month" : "List for \(store.unitPrice(each))")) { submit(spec, each: each, count: 1) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(spec.block != nil || sending)
                .accessibilityIdentifier("trade-list")
        }
    }

    @ViewBuilder private func placeBlocked(_ spec: TradeEditorSpec, ref: AssetRef) -> some View {
        let contract: PaymentContract? = spec.isRent ? nil : store.engine?.state.openContracts(on: ref).first
        let thing: String = ref.kind == .plot ? "plot" : "building"
        PlaceHeadline(title: spec.isRent ? "You cannot let this out yet." : "You cannot sell this \(thing) yet.",
                      sentence: contract == nil ? "" : "You are still paying for it. Pay the rest first.")
        Text(spec.block ?? "").mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("trade-why-not")
        if let contract {
            PlaceFacts(facts: [PlaceFact(value: store.unitPrice(contract.remaining), label: "left to pay"),
                               PlaceFact(value: Figures.counted(contract.daysLeft, "day", "days"), label: "at \(store.unitPrice(contract.dailyPayment)) a day")])
            Button("Open the contract") {
                popupClose?()
                store.push(.contract(contract.id))
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("trade-open-contract")
            Text("You can pay it all at once there. Places like this sell for about \(store.unitPrice(spec.band.referencePrice)), and the sales fee is \(Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0)).")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func placeAsk(_ spec: TradeEditorSpec, each: Double, range: ClosedRange<Double>) -> some View {
        let fair: Double = spec.band.referencePrice
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MarketPageTitle(title: spec.isRent ? "Others ask " + store.unitPrice(fair) + " a month" : "Others sell for " + store.unitPrice(fair))
            priceControls(spec, each: each, range: range)
            Text(PlaceDealWords.against(each: each, market: fair, money: store.unitPrice(fair))).marketType(13, 400, MB.inkSoft)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if case .place(let ref) = target, let rule = store.engine?.guestRent(building: ref) {
                GuestOutlookLine(outlook: rule.outlook(each), chance: rule.chanceOfTen(each, weeks: 2))
            }
        }
    }

    private func placeTerm(_ spec: TradeEditorSpec) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("For how many months?").marketType(14, 700)
            MBSegmented(selection: Binding(get: { LeaseTermChoice(rawValue: term) ?? .one }, set: { (t: LeaseTermChoice) in term = t.rawValue }),
                        items: LeaseTermChoice.allCases, title: { (t: LeaseTermChoice) -> String in t.title }, style: .range, label: "Lease term",
                        identifier: { (t: LeaseTermChoice) -> String in "trade-term-\(t.rawValue)" })
            Text((spec.paidTo.map { "Paid to \($0) each week." } ?? "Paid each month, with one month of notice. The first month is paid when they sign."))
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func placeFigures(_ spec: TradeEditorSpec, each: Double, fee: Double) -> some View {
        MarketLines {
            if spec.isRent {
                MarketLine(label: "Fee", value: "None on rent")
                MarketLine(label: spec.paidTo == nil ? "You get each month" : "The company gets each month", value: store.unitPrice(each), tint: MB.gain, strong: true)
            } else {
                MarketLine(label: "The buyer pays", value: store.unitPrice(each))
                MarketLine(label: "Sales fee, \(Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0))", value: "\u{2212}" + store.unitPrice(fee))
                MarketLine(label: "You get", value: store.unitPrice(each - fee), tint: MB.gain, strong: true)
            }
        }
    }

    private func placeLength(_ spec: TradeEditorSpec) -> some View {
        let days: Int = store.engine?.marketListingDays ?? 28
        let after: String = spec.isRent ? "Change it or take it down \(store.appOpen(.airStay) ? "in AirStay" : "from the Map")." : "Renew it or take it down in My listings."
        return RealTimeLabel("It stays up for \(RealTimeWords.days(days)). " + after)
    }
}

enum PlaceDealWords {
    static func against(each: Double, market: Double, money: String) -> String {
        guard market > 0 else { return "" }
        let percent: Int = Int(((each / market - 1) * 100).rounded())
        if percent == 0 { return "At the market price of \(money)." }
        return Figures.percentPoints(Double(abs(percent)), decimals: 0) + (percent > 0 ? " above" : " below") + " the market price of \(money)."
    }
}
