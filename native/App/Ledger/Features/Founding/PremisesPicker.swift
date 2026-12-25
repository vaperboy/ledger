import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct PremisesPicker: View {
    @Environment(GameStore.self) var store
    var plan: NewCompanyPlan
    var cur: Currency
    var refusal: String? = nil
    @Binding var rentIndex: Int?
    @Binding var buying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Premises").mbText(.cardTitle, color: MB.ink)
            switch plan.premisesKind {
            case .none:
                Text("This trade needs no fixed premises, so there is no rent to pay.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            case .home:
                Text("It starts at home: no rent, no deposit. Once the team reaches four people morale and quality slip every week until you move into a workshop or office. You can do that later under Operations.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            case .place:
                placeChoices
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var placeChoices: some View {
        let chosen = rentIndex ?? plan.standardIndex
        ForEach(plan.options) { o in
            optionCard(o, selected: o.index == chosen)
        }
        if let o = plan.options.first(where: { $0.index == chosen }) {
            let modes: [Bool] = o.canBuy ? [false, true] : [false]
            MBSegmented(selection: Binding(get: { buying }, set: { buying = $0; if rentIndex == nil { rentIndex = chosen } }), items: modes, title: { $0 ? "Buy" : "Rent" }, label: "Rent or buy")
            Text(modeNote(o)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if rentIndex == nil { Text("Nothing picked: the standard middle place is rented.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
    }

    static let upfrontName = "deposit and fit-out"

    private func optionCard(_ o: NewCompanyPlan.PremisesOption, selected: Bool) -> some View {
        let kind: String = store.engine?.data.catalog[plan.tradeID]?.premisesKind ?? "office"
        let upfront: String = cur.compact(buying && selected ? o.buyUpfront : o.rentUpfront)
        let line: String = "\(Int(o.squareMetres)) m\u{00B2} \u{00B7} \(cur.compact(o.monthlyRent)) a month"
        return Button {
            MBHaptics.play(.select)
            rentIndex = o.index
            if !o.canBuy { buying = false }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                PremisesPicture(key: ArtLibrary.premisesKey(kind: kind, squareMetres: o.squareMetres, variant: o.index))
                    .padding(.horizontal, -MB.Space.card)
                    .padding(.top, -MB.Space.card)
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(o.name).mbText(.name, color: MB.ink).multilineTextAlignment(.leading)
                        Text(line).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(upfront).mbText(.rowFigure, color: MB.ink)
                        Text(Self.upfrontName).mbText(.caption, color: MB.inkSoft)
                    }
                    .multilineTextAlignment(.trailing)
                }
                .padding(.top, MB.Space.s)
                if let why = o.unavailable ?? (selected ? refusal : nil) {
                    Text(why).mbText(.caption, color: MB.caution).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, MB.Space.xs)
                        .accessibilityIdentifier("premises-refusal")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .card)
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.selectedEdge, lineWidth: 1.5)
                }
            }
        }
        .buttonStyle(MBPressStyle())
        .disabled(o.unavailable != nil)
        .accessibilityLabel("\(o.name), \(line), \(upfront) \(Self.upfrontName), \(o.landlord)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("premises-\(o.index)")
    }

    private func modeNote(_ o: NewCompanyPlan.PremisesOption) -> String {
        if buying {
            return "Buying: \(cur.compact(o.purchasePrice)) and \(cur.compact(o.fitOut)) to fit it out. You choose a seller contract or a bank mortgage before signing. You own the place and pay no rent."
        }
        return "Renting: a deposit of \(cur.compact(o.deposit)) (three months, returned when you leave) and \(cur.compact(o.fitOut)) to fit it out. Then \(cur.compact(o.monthlyRent)) a month. Moving later is possible."
    }
}

private struct PremisesPicture: View {
    var key: String
    private let height: CGFloat = 76

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: MB.Radius.card, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: MB.Radius.card, style: .continuous)
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                ArtLoaded(source: ArtLibrary.premisesSource(key), size: CGSize(width: 360, height: height)) { (phase: ArtPhase) in
                    switch phase {
                    case .image(let image): image.resizable().aspectRatio(contentMode: .fill)
                    default: MB.well
                    }
                }
            }
            .overlay {
                LinearGradient(colors: [.clear, MB.pictureShade], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(shape)
            .accessibilityHidden(true)
    }
}
