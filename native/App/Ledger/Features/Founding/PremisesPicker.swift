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
    @Binding var rentIndex: Int?
    @Binding var buying: Bool

    var body: some View {
        MBCardSection("Premises") {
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
    }

    @ViewBuilder private var placeChoices: some View {
        let chosen = rentIndex ?? plan.standardIndex
        ForEach(plan.options) { o in
            MBChoiceRow(title: o.name, subtitle: "\(Int(o.squareMetres)) m² · \(cur.tidyShort(o.monthlyRent)) a month · \(o.landlord)",
                       trailing: cur.tidyShort(buying && o.index == chosen ? o.buyUpfront : o.rentUpfront) + " up front", selected: o.index == chosen, thumb: premisesThumb(o)) {
                rentIndex = o.index
                if !o.canBuy { buying = false }
            }
        }
        if let o = plan.options.first(where: { $0.index == chosen }) {
            let modes: [Bool] = o.canBuy ? [false, true] : [false]
            MBSegmented(selection: Binding(get: { buying }, set: { buying = $0; if rentIndex == nil { rentIndex = chosen } }), items: modes, title: { $0 ? "Buy" : "Rent" }, label: "Rent or buy")
            Text(modeNote(o)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if rentIndex == nil { Text("Nothing picked: the standard middle place is rented.").mbText(.caption, color: MB.inkSoft) }
        }
    }

    private func premisesThumb(_ o: NewCompanyPlan.PremisesOption) -> MBThumbSpec {
        let kind: String = store.engine?.data.catalog[plan.tradeID]?.premisesKind ?? "office"
        return MBThumbSpec(kind: .premisesPhoto, key: ArtLibrary.premisesKey(kind: kind, squareMetres: o.squareMetres, variant: o.index), glyph: MBGlyph.home, shape: .wide)
    }

    private func modeNote(_ o: NewCompanyPlan.PremisesOption) -> String {
        if buying {
            return "Buying: \(cur.tidyShort(o.purchasePrice)). You pay \(cur.tidyShort(o.downPayment)) down and \(cur.tidyShort(o.fitOut)) to fit it out; the rest is a 15-year commercial mortgage. You own the place and pay no rent, but the money is tied up."
        }
        return "Renting: a deposit of \(cur.tidyShort(o.deposit)) (three months, returned when you leave) and \(cur.tidyShort(o.fitOut)) to fit it out. Then \(cur.tidyShort(o.monthlyRent)) a month. Moving later is possible."
    }
}
