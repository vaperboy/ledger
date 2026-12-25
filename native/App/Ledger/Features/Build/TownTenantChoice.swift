import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct TownTenantSummary: ScreenSummary {
    var status: CityTenantStatus?
    var offers: [CityTenantOffer] = []
    var title = ""
    var subtitle = ""
    var country = ""

    static func make(_ e: GameEngine, ref: AssetRef) -> TownTenantSummary {
        var out = TownTenantSummary()
        guard let building = e.buildBuilding(ref.id) else { return out }
        let placeID: String? = e.state.cityPlaceID(of: ref)
        let parts: [String] = (placeID ?? "").split(separator: ".").map(String.init)
        var address: String = building.district
        if let placeID, parts.count > 2, let found = e.cityMap(cityID: parts[1], countryCode: parts[0])?.place(placeID) { address = found.place.address }
        out.country = parts.first ?? e.state.homeCountryCode
        out.title = address
        out.status = e.cityTenantStatus(building: ref)
        out.offers = out.status == nil ? e.cityTenantOffers(building: ref) : []
        let usual: Double = building.fairRentPerUnit * Double(building.units)
        out.subtitle = "\(Int(building.sizeM2.rounded())) m\u{00B2}, usual rent \(BuildText.money(usual, e.homeCurrency)) a month"
        return out
    }
}

enum TenantWords {
    static func name(_ kind: String, _ surname: String) -> String {
        switch kind {
        case "family": return "The \(surname) family"
        case "couple": return "The \(surname) couple"
        case "students": return "Three students"
        case "band": return "Loud band"
        default: return surname
        }
    }

    static func people(_ kind: String) -> Int {
        switch kind {
        case "students": return 3
        case "worker": return 1
        default: return 2
        }
    }

    static func span(_ months: Int) -> String { months >= 24 && months % 12 == 0 ? "\(months / 12) years" : "\(months) months" }

    static func wear(_ perWeek: Double) -> (word: String, bars: Int) {
        if perWeek < 0.1 { return ("low", 1) }
        if perWeek < 0.2 { return ("some", 2) }
        if perWeek < 0.4 { return ("high", 3) }
        return ("very high", 4)
    }

    static func complaints(_ perYear: Double) -> (word: String, bars: Int) {
        if perYear < 1 { return ("rare", 1) }
        if perYear < 3 { return ("some", 2) }
        if perYear < 4 { return ("often", 3) }
        return ("many", 4)
    }

    static func tint(_ bars: Int) -> Color { bars <= 1 ? MB.gain : bars <= 3 ? MB.caution : MB.loss }
}

struct TownTenantEntry: View {
    var ref: AssetRef
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: TownTenantSummary? = store.summary("tenants.\(ref.id)") { (e: GameEngine) -> TownTenantSummary in TownTenantSummary.make(e, ref: ref) }
        if let held, held.status != nil || !held.offers.isEmpty {
            MBRowStack {
                Button { MBHaptics.play(.tick); store.push(.tenants(ref.id)) } label: {
                    MBRow(title: held.status.map { TenantWords.name($0.lodger.kind, $0.lodger.name) } ?? "Who gets it?",
                          subtitle: held.status == nil ? "\(held.offers.count) households want to move in" : "Living here now", chevron: true,
                          leading: { MBIconView(.people, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("tenant-section")
            }
        }
    }
}

struct TownTenantPage: View {
    var buildingID: Int
    @Environment(GameStore.self) private var store
    @State private var picked: String?
    @State private var pending: PendingAction?

    private var ref: AssetRef { AssetRef(kind: .building, id: buildingID) }

    var body: some View {
        let held: TownTenantSummary? = store.summary("tenants.\(buildingID)") { (e: GameEngine) -> TownTenantSummary in TownTenantSummary.make(e, ref: ref) }
        MBScroll {
            if let held {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    if let status = held.status {
                        living(status)
                    } else if held.offers.isEmpty {
                        Text("Nobody is asking for this home right now.").mbText(.body, color: MB.inkSoft)
                    } else {
                        choose(held)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .mbScreen(title: title(held), subtitle: subtitle(held))
        .mbConfirm($pending)
        .mbPhoneStyle(PhoneApp.airStay.look)
        .accessibilityIdentifier("tenant-page")
    }

    private func title(_ held: TownTenantSummary?) -> String {
        guard let held else { return "Tenants" }
        return held.status == nil ? "Who gets \(held.title)?" : held.title
    }

    private func subtitle(_ held: TownTenantSummary?) -> String {
        guard let held else { return "" }
        guard let status = held.status else { return held.subtitle }
        return "\(TenantWords.name(status.lodger.kind, status.lodger.name)), \(TenantWords.span(status.monthsStayed)) in"
    }

    @ViewBuilder private func choose(_ held: TownTenantSummary) -> some View {
        let chosen: CityTenantOffer? = held.offers.first { $0.id == picked } ?? held.offers.first
        let usual: Double = held.offers.first.map { $0.monthlyRent * 100 / Double(max(1, $0.kind.rentPercent)) } ?? 0
        ForEach(held.offers) { (offer: CityTenantOffer) in
            card(offer, country: held.country, usual: usual, selected: offer.id == chosen?.id)
        }
        Text("You can also wait. New offers come next month.").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity)
        if let chosen {
            Button("Let to \(chosen.kind.id == "family" || chosen.kind.id == "couple" ? "the " + chosen.name + "s" : TenantWords.name(chosen.kind.id, chosen.name).lowercased())") { let_(chosen) }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("tenant-choose")
        }
    }

    private func card(_ offer: CityTenantOffer, country: String, usual: Double, selected: Bool) -> some View {
        let kind: PeopleTuning.TenantKind = offer.kind
        let more: Double = offer.monthlyRent - usual
        let stays: String = "Stays \(TenantWords.span(kind.stayMonths[0])) to \(TenantWords.span(kind.stayMonths[1]))"
        let note: String = kind.id == "family" || kind.id == "couple" ? "\(kind.name), " + stays.lowercased() : stays
        return Button { MBHaptics.play(.select); picked = offer.id } label: {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.l) {
                    faces(offer, country: country)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(TenantWords.name(kind.id, offer.name)).mbText(.name, color: MB.ink)
                        Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(store.buildMoney(offer.monthlyRent)).mbText(.rowFigure, color: MB.ink)
                        Text(abs(more) < 1 ? "a month" : (more > 0 ? "+" : "-") + store.buildMoney(abs(more))).mbText(.caption, color: MB.inkSoft)
                    }
                }
                HStack(spacing: MB.Space.l) {
                    meter("Wear", TenantWords.wear(kind.wearPerWeek))
                    meter("Complaints", TenantWords.complaints(kind.complaintsPerYear))
                }
            }
            .padding(MB.Space.l)
            .mbCard()
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(selected ? MB.brass : Color.clear, lineWidth: 2))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("tenant-\(kind.id)")
    }

    private func faces(_ offer: CityTenantOffer, country: String) -> some View {
        HStack(spacing: -MB.Space.l) {
            ForEach(0..<TenantWords.people(offer.kind.id), id: \.self) { (index: Int) in
                CityFace(art: CityFaces.art(name: offer.name, age: offer.kind.id == "students" ? 22 : offer.kind.id == "couple" ? 68 : 34,
                                            key: "\(offer.id)#\(index)", country: country), name: offer.name)
            }
        }
    }

    private func meter(_ label: String, _ value: (word: String, bars: Int)) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("\(label): \(value.word)").mbText(.caption, color: MB.inkSoft)
            HStack(spacing: MB.Space.xs) {
                ForEach(0..<4, id: \.self) { (index: Int) in
                    Capsule().fill(index < value.bars ? TenantWords.tint(value.bars) : MB.hair).frame(height: 5)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func living(_ status: CityTenantStatus) -> some View {
        if let building = store.buildBuildingNow(buildingID), let art = store.buildingPicture(ref, kind: building.kind, floors: building.floors) {
            BuildingPicture(art: art)
        }
        HStack(alignment: .top, spacing: MB.Space.m) {
            figure(store.buildMoney(status.monthlyRent), "rent a month")
            figure(Figures.percent(status.condition / 100, decimals: 0), "condition")
            figure("\(status.complaints)", status.complaints == 1 ? "complaint" : "complaints")
        }
        let kind: PeopleTuning.TenantKind? = PeopleTuning.bundled.tenantKind(status.lodger.kind)
        Text(status.lodger.lastLate == true ? "Last rent came late." : "Rent is paid on time.")
            .mbText(.caption, color: status.lodger.lastLate == true ? MB.caution : MB.inkSoft)
            .accessibilityIdentifier("tenant-paid")
        if status.complaints > 0, let kind {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(kind.complaintWords).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text("A neighbour").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbCard()
            .accessibilityElement(children: .combine)
        }
        let leaving: Bool = status.monthsLeft <= GameEngine.tenantNoticeMonths
        let calm: Bool = status.lodger.talkedMonth.map { status.monthsStayed <= $0 + CityTenants.calmMonths } ?? false
        MBRowStack {
            Button { talk() } label: {
                MBRow(title: "Talk to them", subtitle: calm ? "They are quieter for a while" : "Quieter for a while",
                      leading: { MBIconView(.people, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(calm ? "Done" : "Free").mbText(.rowFigure, color: MB.ink) })
            }
            .buttonStyle(MBRowButtonStyle())
            .disabled(calm)
            .accessibilityIdentifier("tenant-talk")
            Button { repair() } label: {
                MBRow(title: "Repaint and repair", subtitle: status.repairPrice < 1 ? "Nothing needs doing" : "Back to 100 %",
                      leading: { MBIconView(.wrench, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(status.repairPrice < 1 ? "" : store.buildMoney(status.repairPrice)).mbText(.rowFigure, color: MB.ink) })
            }
            .buttonStyle(MBRowButtonStyle())
            .disabled(status.repairPrice < 1)
            .accessibilityIdentifier("tenant-repair")
            Button { notice() } label: {
                MBRow(title: "Do not renew", subtitle: leaving ? "They leave in \(TenantWords.span(status.monthsLeft))" : "They leave in \(GameEngine.tenantNoticeMonths) months",
                      leading: { MBIconView(.close, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(leaving ? "" : "Free").mbText(.rowFigure, color: MB.ink) })
            }
            .buttonStyle(MBRowButtonStyle())
            .disabled(leaving)
            .accessibilityIdentifier("tenant-end")
        }
        if !calm {
            Button("Talk to \(TenantWords.name(status.lodger.kind, status.lodger.name).lowercased())") { talk() }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("tenant-talk-main")
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.pageTitle).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func let_(_ offer: CityTenantOffer) {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.chooseCityTenant(building: ref, offerID: offer.id) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show("\(TenantWords.name(offer.kind.id, offer.name)) moved in.", tone: "good")
        }
    }

    private func talk() {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.talkToCityTenant(building: ref) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show("They say they will keep it down.", tone: "good")
        }
    }

    private func repair() {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.repairCityTenantHome(building: ref) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show("The home is repaired.", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("Not enough cash for the repair.", tone: "warn")
        }
    }

    private func notice() {
        pending = PendingAction(title: "Do not renew", message: "They leave in \(GameEngine.tenantNoticeMonths) months. You can then choose new tenants.", button: "Do not renew", destructive: true, alwaysAsk: true) {
            _ = store.act { (e: inout GameEngine) -> Bool in e.giveCityTenantNotice(building: ref) }
        }
    }
}
