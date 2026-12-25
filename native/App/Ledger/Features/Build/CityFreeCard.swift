import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

struct CityWantsSummary: ScreenSummary {
    var seekers: [CityHomeSeeker] = []
}

enum CityWantsWords {
    static let headline = "Who wants to live here?"
    static let caption = "of 100 people"

    static func title(_ stage: CityLifeStage) -> String {
        switch stage {
        case .family: return "Families"
        case .worker: return "Workers"
        case .older: return "Older people"
        case .student: return "Students"
        }
    }

    static func age(_ stage: CityLifeStage) -> Int {
        switch stage {
        case .family: return 36
        case .worker: return 29
        case .older: return 67
        case .student: return 21
        }
    }
}

extension GameStore {
    func citySeekers(placeID: String) -> [CityHomeSeeker] {
        let held: CityWantsSummary? = summary("city.wants.\(placeID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityWantsSummary in
            CityWantsSummary(seekers: e.cityWantsHome(placeID: placeID))
        }
        return held?.seekers ?? []
    }
}

struct CitySeekerFace: View {
    var seeker: CityHomeSeeker
    var place: CityPlaceRead
    var size: MBPortrait.Size = .m

    var body: some View {
        CityFace(art: CityFaces.art(name: CityWantsWords.title(seeker.stage), age: CityWantsWords.age(seeker.stage), key: "\(place.id).\(seeker.id)", country: place.countryCode),
                 name: CityWantsWords.title(seeker.stage), size: size)
    }
}

struct CitySeekerList: View {
    var place: CityPlaceRead
    var seekers: [CityHomeSeeker]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Who wants to live here, and why").mbFace(15, 800, MB.brass).padding(.bottom, MB.Space.xs).accessibilityAddTraits(.isHeader)
            ForEach(seekers) { (seeker: CityHomeSeeker) in
                VStack(spacing: 0) {
                    Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
                    HStack(spacing: MB.Space.m) {
                        CitySeekerFace(seeker: seeker, place: place)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(CityWantsWords.title(seeker.stage)).mbFace(16, 700, MB.ink)
                            Text(seeker.note).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: MB.Space.s)
                        Text("\(seeker.outOfHundred) of 100").mbFace(15, 800, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.vertical, MB.Space.s)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-wants")
    }
}

struct CityFreeCard: View {
    var summary: CityMapSummary
    var place: CityPlaceRead
    var details: () -> Void
    var close: () -> Void
    @Environment(GameStore.self) private var store

    private var isPlot: Bool { place.place.floorM2 == 0 }

    private var rentTerms: CityDealTerms? {
        guard place.place.kind == .farm, let engine = store.engine,
              let profile = engine.cityProfile(cityID: place.cityID, countryCode: place.countryCode),
              let company = engine.cityCompanies(for: place.place, in: profile).first else { return nil }
        return engine.cityDealTerms(placeID: place.id, companyID: company.id, cityID: place.cityID, countryCode: place.countryCode, rent: place.monthlyRent, price: place.price)
    }

    static func overline(_ kind: CityPlaceKind, plot: Bool, rents: Bool) -> String {
        if plot { return "Plot for sale" }
        let name: String = kind == .house ? "House" : "Farm"
        return rents ? "\(name) to rent or buy" : "\(name) for sale"
    }

    static func sentence(floorM2: Int, landM2: Int, floors: Int, area: String, residents: Int, kind: CityPlaceKind) -> String {
        if floorM2 == 0 { return "\(landM2) m\u{00B2} in the \(area.lowercased()). Nothing is built here." }
        if kind == .farm { return "\(floorM2) m\u{00B2}. No farmer yet." }
        let storeys: String = floors == 1 ? "one floor" : "\(floors) floors"
        let living: String = residents == 0 ? "Nobody lives here." : Figures.counted(residents, "person rents", "people rent") + " here."
        return "\(floorM2) m\u{00B2}, \(storeys). \(living)"
    }

    var body: some View {
        let seekers: [CityHomeSeeker] = isPlot ? store.citySeekers(placeID: place.id) : []
        let terms: CityDealTerms? = rentTerms
        let area: String = place.zoneName.isEmpty ? place.place.area.name() : place.zoneName
        let refusal: String? = store.engine.flatMap { CityPlaceWords.reservedRefusal($0, place) }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Self.overline(place.place.kind, plot: isPlot, rents: terms != nil).uppercased()).mbFace(12, 800, MB.brass)
                    Text(place.place.address).mbFace(20, 800, MB.ink, .title).lineLimit(2).accessibilityAddTraits(.isHeader)
                    Text(Self.sentence(floorM2: place.place.floorM2, landM2: place.place.landM2, floors: place.place.floors, area: area,
                                       residents: place.place.residents(), kind: place.place.kind))
                        .mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    if place.place.starter {
                        Text(CityPlaceWords.reserved).mbFace(12, 700, MB.brass).accessibilityIdentifier("city-reserved")
                    }
                }
                Spacer(minLength: MB.Space.s)
                Button(action: close) {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
                .accessibilityIdentifier("city-place-close")
            }
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
            if !seekers.isEmpty { faces(seekers) } else { reasons }
            if place.place.residents() > 0 {
                Button("Who lives here") { store.push(.cityResidents(placeID: place.id)) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-residents")
            }
            if let refusal { BuildNote(text: refusal) }
            HStack(spacing: MB.Space.s) {
                if isPlot {
                    Button("Details", action: details)
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("city-see")
                        .fixedSize(horizontal: true, vertical: false)
                }
                if let terms {
                    Button("Buy \(summary.currency.compact(Double(place.price)))", action: buy)
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .disabled(refusal != nil)
                        .accessibilityIdentifier("city-buy")
                    Button("Rent \(summary.currency.compact(terms.monthlyRent)) a month", action: details)
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("city-rent")
                } else {
                    Button("Buy for \(summary.currency.amount(Double(place.price)))", action: buy)
                        .buttonStyle(BuildButtonStyle())
                        .disabled(refusal != nil)
                        .accessibilityIdentifier("city-buy")
                }
            }
            if !isPlot {
                Button(action: details) {
                    PlotMoreRow(icon: nil, title: "Details", detail: "Prices nearby, what fits here")
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("city-see")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-free-card")
    }

    private func faces(_ seekers: [CityHomeSeeker]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(CityWantsWords.headline).mbFace(15, 800, MB.ink)
                Text(CityWantsWords.caption).mbFace(12, 500, MB.inkSoft)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(seekers) { (seeker: CityHomeSeeker) in
                    VStack(spacing: MB.Space.xxs) {
                        CitySeekerFace(seeker: seeker, place: place)
                        Text("\(seeker.outOfHundred)").mbFace(17, 800, MB.ink, .figure)
                        Text(CityWantsWords.title(seeker.stage).lowercased()).mbFace(12, 500, MB.inkSoft).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder private var reasons: some View {
        if let read = summary.read {
            let found: [CityReason] = Array(store.cityWhy(read, placeID: place.id).prefix(3))
            CityReasonList(reasons: found)
        }
    }

    private func buy() {
        guard !AccountGate.shared.stops(.cityPlace) else { return }
        let choice = CityPlaceChoice(placeID: place.id, countryCode: place.countryCode, cityID: place.cityID, address: place.place.address,
                                     monthlyRent: place.monthlyRent, price: place.price)
        store.push(.contractDeal(.cityPlace(choice, shared: summary.shared)))
    }
}
