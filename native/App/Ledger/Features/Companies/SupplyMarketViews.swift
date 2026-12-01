import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum SupplyMarketWords {
    static func price(_ tier: Int) -> String { ["Cheaper", "Usual price", "Dearer"][min(2, max(0, tier))] }
    static func quality(_ tier: Int) -> String { SupplyMarketCatalogue.qualityTiers[min(2, max(0, tier))] + " quality" }
    static func lead(_ days: Int) -> String { days <= 0 ? "Continuous" : days == 1 ? "Next day" : "\(days) days lead" }
    static func percent(_ share: Double) -> String { "\(Int(saturating: (share * 100).rounded()))%" }
    static func place(_ l: SupplyListing) -> String { l.country.isEmpty ? l.city : "\(l.city), \(l.country)" }

    static func tint(_ w: DeliveryWord) -> Color {
        switch w {
        case .reliable: return MB.gain
        case .mostlyReliable: return MB.inkSoft
        case .unproven: return MB.caution
        case .struggling: return MB.loss
        }
    }

    static func state(_ w: DeliveryWord) -> MBStatusPill.State {
        switch w {
        case .reliable: return .ok
        case .mostlyReliable: return .closed
        case .unproven: return .tight
        case .struggling: return .bad
        }
    }
}

struct SupplyListingCard: View {
    var listing: SupplyListing
    var known: Bool
    var availability: SupplyAvailability
    var landed: SupplyLanded.Row?
    var currency: Currency?
    var landedPriced = false
    var selected = false
    var action: () -> Void

    init(listing: SupplyListing, known: Bool, availability: SupplyAvailability, landed: SupplyLanded.Row? = nil, currency: Currency? = nil, landedPriced: Bool = false,
         selected: Bool = false, action: @escaping () -> Void) {
        self.listing = listing
        self.known = known
        self.availability = availability
        self.landed = landed
        self.currency = currency
        self.landedPriced = landedPriced
        self.selected = selected
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBCrestWell(art: EmpireArt.logo(listing.logoID), size: .s44, label: listing.companyName.isEmpty ? listing.ownerName : listing.companyName)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text(listing.ownerName + (listing.companyName.isEmpty ? "" : " \u{00B7} " + listing.companyName)).mbText(.name, color: MB.ink).lineLimit(2)
                        Spacer(minLength: MB.Space.s)
                        MBStatusPill(text: listing.word.rawValue, state: SupplyMarketWords.state(listing.word))
                    }
                    if known || FriendTies.tag(friend: listing.isFriend) != nil {
                        HStack(spacing: MB.Space.xs) {
                            if known { MBStatusPill(text: "Known supplier", state: .live) }
                            if let tag = FriendTies.tag(friend: listing.isFriend) { MBStatusPill(text: tag, state: .live) }
                        }
                    }
                    Text("\(listing.tradeName) \u{00B7} \(SupplyMarketWords.place(listing))").mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    Text("\(listing.lineName) \u{00B7} \(SupplyMarketWords.price(listing.priceTier)) \u{00B7} \(SupplyMarketWords.quality(listing.qualityTier))")
                        .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    Text("\(SupplyGuards.effectiveCapacity(listing)) units/week \u{00B7} \(SupplyMarketWords.lead(listing.leadDays)) \u{00B7} minimum \(listing.minOrder)")
                        .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    if let landed, let currency { LandedCostLines(row: landed, currency: currency, priced: landedPriced) }
                    if let limit = SupplyGuards.limitText(listing) { Text(limit).mbText(.caption, color: MB.caution) }
                    if let why = availability.message, availability != .available {
                        Text(why).mbText(.caption, color: MB.loss)
                    }
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(selected ? AnyShapeStyle(LinearGradient(colors: [MB.selectedTop, MB.selectedBottom], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.clear))
            }
            .overlay { shape.strokeBorder(selected ? MB.selectedEdge : MB.cardHair, lineWidth: selected ? 1.5 : MB.Stroke.hair) }
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
