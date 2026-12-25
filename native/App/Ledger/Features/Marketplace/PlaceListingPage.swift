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
            placePicture(ref)
            Text(spec.title).mbFace(13, 700, MB.inkSoft)
            if unreached { MBEmptyState.error(title: CityWords.unreachable, retry: { refusal = nil; submit(spec, each: each, count: 1) }) }
            if blocked {
                placeBlocked(spec, ref: ref)
            } else {
                placeAsk(spec, each: each, range: range)
                if spec.isRent {
                    placeTerm(spec)
                } else {
                    placeFigures(each: each, fee: fee)
                }
                marketStrip(spec, each: each)
                if let reason = unreached ? nil : refusal {
                    Text(reason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("trade-why-not")
                }
                if type.isAccessibilitySize { placeLength(spec) }
            }
        }
        .mbSheetTitle(spec.isRent ? "Let it out" : "Sell it")
        .mbSheetFooter(when: !blocked) {
            Button(sending ? "Listing..." : (spec.isRent ? "List for \(store.unitPrice(each)) a month" : "List for \(store.unitPrice(each))")) { submit(spec, each: each, count: 1) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(spec.block != nil || sending)
                .accessibilityIdentifier("trade-list")
            if !type.isAccessibilitySize { placeLength(spec) }
        }
    }

    @ViewBuilder private func placePicture(_ ref: AssetRef) -> some View {
        Group {
            if ref.kind == .building, let building = store.buildBuildingNow(ref.id), let art = store.buildingPicture(ref, kind: building.kind, floors: building.floors) {
                BuildingPicture(art: art, height: 190)
            } else {
                Color.clear
                    .frame(height: 170)
                    .overlay { GeometryReader { (geo: GeometryProxy) in BrandPhoto(source: photo, size: geo.size, icon: .building) } }
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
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

    @ViewBuilder private func placeAsk(_ spec: TradeEditorSpec, each: Double, range: ClosedRange<Double>) -> some View {
        let fair: Double = spec.band.referencePrice
        let mark: Double = min(max(fair, range.lowerBound), range.upperBound)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(spec.isRent ? "What rent do you want?" : "What price do you want?").mbFace(27, 800, MB.ink, .title).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(store.unitPrice(each)).mbFace(40, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
                if spec.isRent { Text("a month").mbFace(17, 700, MB.inkSoft) }
            }
            .accessibilityElement(children: .combine)
            Text(PlaceDealWords.against(each: each, market: fair, money: store.unitPrice(fair))).mbFace(15, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if case .place(let ref) = target, let rule = store.engine?.guestRent(building: ref) {
                GuestOutlookLine(outlook: rule.outlook(each), chance: rule.chanceOfTen(each, weeks: 2))
            }
        }
        VStack(spacing: MB.Space.xs) {
            placeMarkButton(each: each, mark: mark, range: range)
            MBSlider(value: Binding(get: { each }, set: { (v: Double) in price = min(max((v * 100).rounded() / 100, range.lowerBound), range.upperBound) }), range: range,
                     step: max(0.01, (range.upperBound - range.lowerBound) / 200), marks: [], label: spec.isRent ? "Monthly rent" : "Asking price")
                .accessibilityIdentifier("trade-price")
            HStack(alignment: .firstTextBaseline) {
                Text(store.unitPrice(range.lowerBound)).mbText(.micro, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(store.unitPrice(range.upperBound) + (spec.isRent ? ", nobody pays more" : ", the most you can ask")).mbText(.micro, color: MB.inkSoft)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private func placeMarkButton(each: Double, mark: Double, range: ClosedRange<Double>) -> some View {
        let atMarket: Bool = abs(each - mark) < 0.005
        let share: CGFloat = CGFloat((mark - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.01))
        let chip: CGFloat = 170
        return GeometryReader { (geo: GeometryProxy) in
            let x: CGFloat = 14 + max(geo.size.width - 28, 1) * share
            ZStack(alignment: .topLeading) {
                Rectangle().fill(MB.gain).frame(width: 2, height: MB.Space.m)
                    .offset(x: x - 1, y: MB.Space.touch)
                MBChip(title: atMarket ? "At market price" : "Use market price", isSelected: atMarket) { price = mark }
                    .accessibilityIdentifier("trade-price-market")
                    .frame(width: chip, height: MB.Space.touch)
                    .offset(x: min(max(x - chip / 2, 0), max(geo.size.width - chip, 0)))
            }
        }
        .frame(height: MB.Space.touch + MB.Space.m)
    }

    private func placeTerm(_ spec: TradeEditorSpec) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("For how long?").mbFace(15, 800, MB.gain)
            MBSegmented(selection: Binding(get: { LeaseTermChoice(rawValue: term) ?? .one }, set: { (t: LeaseTermChoice) in term = t.rawValue }),
                        items: LeaseTermChoice.allCases, title: { (t: LeaseTermChoice) -> String in t.title }, style: .range, label: "Lease term",
                        identifier: { (t: LeaseTermChoice) -> String in "trade-term-\(t.rawValue)" })
            Text((spec.paidTo.map { "Paid to \($0) each week." } ?? "First rent when they sign.") + " No fee. One month of notice.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func placeFigures(each: Double, fee: Double) -> some View {
        VStack(spacing: MB.Space.s) {
            MBHairline()
            TradeFigure(label: "Buyer pays", value: store.unitPrice(each))
            TradeFigure(label: "Sales fee, \(Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0))", value: "\u{2212}" + store.unitPrice(fee))
            TradeFigure(label: "You get", value: store.unitPrice(each - fee), tint: MB.gain)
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
