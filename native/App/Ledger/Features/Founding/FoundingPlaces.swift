import SwiftUI
import GameCore
import Countries
import Simulation

enum PlaceSort {
    case rent, size

    var title: String { self == .rent ? "Lowest rent first" : "Biggest first" }
    var other: PlaceSort { self == .rent ? .size : .rent }

    func sorted(_ options: [NewCompanyPlan.PremisesOption]) -> [NewCompanyPlan.PremisesOption] {
        options.sorted { (a: NewCompanyPlan.PremisesOption, b: NewCompanyPlan.PremisesOption) -> Bool in
            if (a.unavailable == nil) != (b.unavailable == nil) { return a.unavailable == nil }
            return self == .rent ? a.monthlyRent < b.monthlyRent : a.squareMetres > b.squareMetres
        }
    }

    static func count(_ options: [NewCompanyPlan.PremisesOption]) -> String {
        let free: Int = options.filter { $0.unavailable == nil }.count
        let taken: Int = options.count - free
        return taken == 0 ? "\(free) free" : "\(free) free, \(taken) taken"
    }
}

struct PlaceLook: Identifiable, Equatable {
    var id: Int
}

extension FoundCompanyScreen {
    @ViewBuilder func placeList(_ plan: NewCompanyPlan, _ cur: Currency) -> some View {
        CityPageHeading(title: "Pick the one you like", text: "Nothing is picked for you. Tap one to look closer.")
        if mapNeed != nil { FoundingMapDoor { onMap = true } }
        HStack(alignment: .firstTextBaseline) {
            Text(PlaceSort.count(plan.options)).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Button(placeSort.title) { placeSort = placeSort.other }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("places-sort")
        }
        let rows: [NewCompanyPlan.PremisesOption] = placeSort.sorted(plan.options)
        let first: Int? = rows.first { $0.unavailable == nil }?.index
        VStack(spacing: 0) {
            ForEach(rows) { (o: NewCompanyPlan.PremisesOption) in
                placeRow(o, plan, cur, coached: draft.pick == nil && o.index == first)
                MBHairline()
            }
        }
        if draft.pick != nil, let why = summary?.placeRefusal {
            Text(why).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("premises-refusal")
        }
    }

    private func placeKey(_ o: NewCompanyPlan.PremisesOption, _ plan: NewCompanyPlan) -> String {
        let kind: String = store.engine?.data.catalog[plan.tradeID]?.premisesKind ?? "office"
        return ArtLibrary.premisesKey(kind: kind, squareMetres: o.squareMetres, variant: o.index)
    }

    private func placeRow(_ o: NewCompanyPlan.PremisesOption, _ plan: NewCompanyPlan, _ cur: Currency, coached: Bool) -> some View {
        let chosen: Bool = draft.pick?.listingIndex == o.index
        return Button {
            MBHaptics.play(.select)
            looking = PlaceLook(id: o.index)
        } label: {
            HStack(spacing: MB.Space.m) {
                PlacePicture(key: placeKey(o, plan), width: 64, height: 52)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("\(o.name), \(Int(o.squareMetres)) m\u{00B2}").mbText(.name, color: MB.ink)
                    Text(o.unavailable ?? "\(cur.compact(o.rentUpfront)) to move in").mbText(.caption, color: o.unavailable == nil ? MB.inkSoft : MB.caution)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(cur.compact(o.monthlyRent)).mbText(.rowFigure, color: MB.ink)
                    Text("a month").mbText(.caption, color: MB.inkSoft)
                }
                if chosen { MBIconView(.check, size: MB.Icon.s, color: MB.brass) }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(o.unavailable == nil ? 1 : 0.55)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(o.unavailable != nil)
        .coachAnchor(.foundPlace, enabled: coached)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("premises-\(o.index)")
    }

    @ViewBuilder func placeCard(_ look: PlaceLook) -> some View {
        if let s = summary, let plan = s.plan, let o = plan.options.first(where: { $0.index == look.id }) {
            let cur: Currency = s.currency
            VStack(alignment: .leading, spacing: MB.Space.m) {
                PlacePicture(key: placeKey(o, plan), width: nil, height: 140)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(o.name).mbText(.cardTitle)
                    Text("\(Int(o.squareMetres)) m\u{00B2}, from \(o.landlord)").mbText(.caption, color: MB.inkSoft)
                }
                VStack(spacing: MB.Space.xs) {
                    FoundingFigure(label: "Rent a month", amount: o.monthlyRent, currency: cur)
                    FoundingFigure(label: "To move in", amount: o.rentUpfront, currency: cur)
                    FoundingFigure(label: "Deposit, returned when you leave", amount: o.deposit, currency: cur)
                    FoundingFigure(label: "Making it ready", amount: o.fitOut, currency: cur)
                }
                if o.canBuy {
                    Button("Buy, \(cur.compact(o.purchasePrice))") { take(o, buy: true) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("place-buy")
                    Text("You choose a seller contract or a bank mortgage before signing. You pay no rent.")
                        .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Button("Rent this place") { take(o, buy: false) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("place-rent")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.l)
        }
    }

    private func take(_ o: NewCompanyPlan.PremisesOption, buy: Bool) {
        MBSound.play(.select)
        if o.index == NewCompanyPlan.Pick.mapIndex, let spot = draft.pick?.place {
            draft.pick = .onMap(spot, buy: buy)
        } else {
            draft.pick = NewCompanyPlan.Pick(listingIndex: o.index, buy: buy)
        }
        looking = nil
    }
}

private struct PlacePicture: View {
    var key: String
    var width: CGFloat?
    var height: CGFloat

    var body: some View {
        Color.clear
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .overlay {
                ArtLoaded(source: ArtLibrary.premisesSource(key), size: CGSize(width: width ?? 360, height: height)) { (phase: ArtPhase) in
                    switch phase {
                    case .image(let image): image.resizable().aspectRatio(contentMode: .fill)
                    default: MB.well
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct FoundingFigure: View {
    var label: String
    var amount: Double
    var currency: Currency
    var word: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let word { Text(word).mbText(.caption, color: MB.gain) }
            Spacer(minLength: MB.Space.s)
            Text(currency.amount(amount)).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }
}
