import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import LateGame
import Simulation

struct CityWhy: ScreenSummary {
    var reasons: [CityReason] = []
}

extension GameStore {
    func cityWhy(_ read: CityMapRead, placeID: String) -> [CityReason] {
        let held: CityWhy? = summary("city.why.\(read.countryCode).\(read.cityID).\(placeID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityWhy in
            CityWhy(reasons: e.cityReasons(for: placeID, in: read))
        }
        return held?.reasons ?? []
    }
}

enum CityPlaceWords {
    static let reserved = "Reserved for new players"

    static func reservedRefusal(_ e: GameEngine, _ place: CityPlaceRead) -> String? {
        e.cityProfile(cityID: place.cityID, countryCode: place.countryCode).flatMap { e.starterRefusal(place.place, profile: $0) }
    }

    static func starter(mine: Bool) -> String {
        mine ? "Starter place for new players. It can be sold \(LateTuning.bundled.newPlayer.starterResaleDays) days after you take it." : reserved + "."
    }

    static func taxRules() -> String {
        let rules = CityTuning.bundled.rules
        return "Land tax goes up \(Figures.percentPoints(Double(rules.emptyPlotStepPercent), decimals: 0)) for every month a plot stays empty, up to \(rules.emptyPlotCapPercent / 100) times as much. Holding more than \(Figures.percent(rules.hoardFreeShare, decimals: 0)) of an area raises the tax and adds a one-time city fee when you buy."
    }

    static func households(_ residents: Int) -> Int {
        let each: Int = max(1, PeopleTuning.bundled.residents.household)
        return (residents + each - 1) / each
    }

    static func kind(_ kind: CityPlaceKind, residents: Int) -> String {
        kind == .house && households(residents) > 2 ? "Block of flats" : CityMapText.kind(kind)
    }

    static func heading(_ kind: CityPlaceKind, floorM2: Int, residents: Int, free: Bool, building: Bool, address: String) -> String {
        if building { return "Building here, \(address)" }
        let name: String = Self.kind(kind, residents: residents)
        guard free else { return "\(name), \(address)" }
        if floorM2 == 0 { return "\(name), \(address)" }
        return kind == .house ? "\(name) for sale, \(address)" : "\(name) to rent, \(address)"
    }

    static func heading(_ place: CityPlaceRead, building: Bool = false) -> String {
        heading(place.place.kind, floorM2: place.place.floorM2, residents: place.place.residents(), free: place.status == .free, building: building, address: place.place.address)
    }

    static func lives(_ kind: CityPlaceKind, residents: Int) -> String {
        let homes: Int = households(residents)
        return PlaceSentences.lives(residents: residents, homes: homes, flats: kind == .house && homes > 2)
    }

    static func freeState(_ kind: CityPlaceKind, floorM2: Int, residents: Int) -> String {
        if floorM2 == 0 { return "Free plot" }
        let sold: String = PlaceSentences.city(house: kind == .house, free: true, built: true)
        if kind != .house { return "Empty. " + sold }
        return PlaceSentences.lives(residents: residents, homes: 1, flats: false) + " " + sold
    }

    static func overline(_ place: CityPlaceRead) -> String {
        let residents: Int = place.place.residents()
        return PlaceSentences.overline(kind: kind(place.place.kind, residents: residents), residents: residents, free: place.status == .free)
    }

    static func cardLine(_ place: CityPlaceRead, currency: Currency) -> String {
        if place.place.floorM2 == 0 { return size(place, currency: currency) }
        let figure: String = CityMapText.figure(place, currency: currency)
        return [figure, "\(place.place.floorM2) m\u{00B2} \(PlaceSentences.floors(place.place.floors))"].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func state(_ place: CityPlaceRead) -> String {
        guard place.status == .free else { return CityMapText.state(place) }
        return freeState(place.place.kind, floorM2: place.place.floorM2, residents: place.place.residents())
    }

    static func homes(residents: Int) -> String {
        Figures.counted(households(residents), "home", "homes") + ", " + Figures.counted(residents, "person", "people")
    }

    static func plotSize(landM2: Int, price: String) -> String {
        "\(landM2) m\u{00B2}, costs \(price)"
    }

    static func size(_ place: CityPlaceRead, currency: Currency) -> String {
        let free: Bool = place.status == .free && place.offer == nil
        if place.place.floorM2 == 0 && free { return plotSize(landM2: place.place.landM2, price: currency.compact(Double(place.price))) }
        var parts: [String] = [place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2} of land"]
        if place.place.floorM2 > 0 { parts.append(place.place.floors == 1 ? "1 floor" : "\(place.place.floors) floors") }
        let house: Bool = place.place.kind == .house
        let figure: String = CityMapText.figure(place, currency: currency)
        if !figure.isEmpty && !(house && free) { parts.append(figure) }
        var sentences: [String] = [parts.joined(separator: ", ")]
        if house && place.place.residents() > 0 { sentences.insert(homes(residents: place.place.residents()), at: 0) }
        if house && free { sentences.append("Price " + figure) }
        return sentences.joined(separator: ". ")
    }

    static func cardButton(_ kind: CityPlaceKind, free: Bool, residents: Int = 0) -> String {
        guard free else { return "Open" }
        guard kind == .house else { return "See the place" }
        return residents > 0 ? "See this building" : "See this house"
    }

    static func suggestsBusiness(_ kind: CityPlaceKind, floorM2: Int) -> Bool {
        floorM2 > 0 && kind != .house
    }

    static func offersFunding(mine: Bool, floorM2: Int, ownLand: Bool, building: Bool) -> Bool {
        mine && floorM2 == 0 && ownLand && !building
    }

    static func allowedCount(_ kinds: Int) -> String {
        "Can build " + Figures.counted(kinds, "kind", "kinds") + " here"
    }

    static func taxLabel(floorM2: Int) -> String {
        floorM2 == 0 ? "land tax at the start" : "land tax a game month"
    }

    static func protect(floorM2: Int) -> String {
        floorM2 == 0 ? "Protect against damage" : "Protect the place"
    }

    static func built(_ progress: Double) -> String {
        Figures.percent(progress, decimals: 0) + " built."
    }
}

struct CityReasonList: View {
    var reasons: [CityReason]

    static func icon(good: Bool) -> MBIcon { good ? .check : .close }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(reasons.enumerated()), id: \.offset) { (_: Int, reason: CityReason) in
                CityAreaRow(icon: Self.icon(good: reason.good), tint: reason.good ? MB.gain : MB.loss, title: reason.text)
            }
        }
        .accessibilityIdentifier("city-reasons")
    }
}

struct CityDisclosureRow<Content: View>: View {
    var title: String
    var identifier: String
    @ViewBuilder var content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.tick)
                open.toggle()
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text(title).mbFace(13, 700, MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                        .rotationEffect(.degrees(open ? -90 : 90))
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
            if open { content() }
        }
    }
}
