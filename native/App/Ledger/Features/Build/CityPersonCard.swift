import SwiftUI
import GameCore
import Countries
import Employees
import Property
import Simulation

enum CityFaces {
    static func art(name: String, age: Int, key: String, country: String) -> MBArtKey? {
        let seed: Int = key.unicodeScalars.reduce(0) { (total: Int, scalar: Unicode.Scalar) -> Int in (total &* 31 &+ Int(scalar.value)) % 1_000_003 }
        let traits: FaceTraits = FaceTraits.of(id: seed, name: name, age: age, countryCode: country)
        return FaceCatalog.pick(traits, style: .casual, isTaken: { (_: FaceKey) -> Bool in false }).map { MBArtKey.face($0.string) }
    }

    static func art(_ face: String?) -> MBArtKey? {
        face.map { MBArtKey.face($0) }
    }
}

struct CityFace: View {
    var art: MBArtKey?
    var name: String
    var size: MBPortrait.Size = .m

    var body: some View {
        MBPortrait(face: art, name: name, mood: nil, size: size, label: name, ring: .none)
    }
}

enum CityVisitWords {
    static func often(_ visits: Int, morning: Bool) -> String {
        "\(visits) " + (morning ? (visits == 1 ? "morning" : "mornings") : (visits == 1 ? "visit" : "visits")) + " a week"
    }
}

struct CityPersonSummary: ScreenSummary {
    struct Visit: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var note: String
        var companyID: Int?
        var icon: Int
    }

    var person: CityPerson?
    var line = ""
    var visits: [Visit] = []
    var work: String?
    var workNote = ""
    var ownCompany: Int?
    var ownTitle = ""
    var ownTrade = ""
    var face: String?
    var job = ""
    var home = ""

    static func make(_ e: GameEngine, personID: String) -> CityPersonSummary {
        guard let day = e.cityPersonCard(personID: personID) else { return CityPersonSummary() }
        var maps: [String: CityNeighbourhood] = [:]
        var out = make(e, day: day, maps: &maps)
        out.face = CityPeopleFaces.keys(e.cityResidents(homeID: day.person.homeID))[personID]
        return out
    }

    static func make(_ e: GameEngine, day: PeopleDay, maps: inout [String: CityNeighbourhood]) -> CityPersonSummary {
        var out = CityPersonSummary()
        out.person = day.person
        out.job = day.job
        out.home = day.homeAddress
        out.line = day.homeAddress.isEmpty ? day.job : "\(day.job), rents a home at \(day.homeAddress)"
        for choice in day.shopping {
            let trade: String = e.data.catalog[choice.shop.trade]?.name.lowercased() ?? choice.shop.trade
            let cafe: Bool = choice.shop.trade == "cafe"
            let title: String = choice.shop.companyID == nil ? "Shops at \(choice.shop.name)" : cafe ? "Gets coffee at your \(trade)" : "Comes to your \(trade)"
            let often: String = CityVisitWords.often(choice.visits, morning: cafe || choice.shop.trade == "bakery")
            out.visits.append(Visit(id: choice.shop.placeID, title: title, note: often + ", " + PeopleTuning.bundled.text(choice.reason).lowercased(), companyID: choice.shop.companyID, icon: cafe ? 1 : 0))
            if out.ownCompany == nil, let company = choice.shop.companyID {
                out.ownCompany = company
                out.ownTitle = "Open your \(trade)"
                out.ownTrade = trade
            }
        }
        if let address = day.workAddress, let place = day.workplaceID {
            out.work = "Works at \(address)"
            let parts: [String] = place.split(separator: ".").map(String.init)
            let town: String = parts.prefix(2).joined(separator: ".")
            if parts.count > 2, maps[town] == nil { maps[town] = e.cityMap(cityID: parts[1], countryCode: parts[0])?.neighbourhood() }
            if let distance = maps[town]?.metres(day.person.homeID, place) {
                let walks: Bool = distance <= PeopleTuning.bundled.staff.walkLimit
                out.workNote = "\(CityStaffHomes.minutes(distance: distance)) minutes " + (walks ? "on foot" : "away")
            }
        }
        return out
    }
}

struct CityPersonCard: View {
    var personID: String
    var close: (() -> Void)? = nil
    var canOpen: Bool = true
    var underRow = false
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: CityPersonSummary? = store.summary("city.person.\(personID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityPersonSummary in
            CityPersonSummary.make(e, personID: personID)
        }
        if let held, let person = held.person {
            VStack(alignment: .leading, spacing: 0) {
                if underRow {
                    Text(held.line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true).padding(.bottom, MB.Space.m)
                } else {
                    head(person, line: held.line, face: held.face)
                }
                ForEach(held.visits) { (visit: CityPersonSummary.Visit) in
                    line(icon: visit.icon == 1 ? .cafe : .cart, tint: visit.companyID == nil ? MB.inkSoft : MB.gain, title: visit.title, note: visit.note)
                }
                if let work = held.work {
                    line(icon: .building, tint: MB.inkSoft, title: work, note: held.workNote)
                }
                if held.visits.isEmpty {
                    Text("No shops within reach yet.").mbText(.caption, color: MB.inkSoft).padding(.vertical, MB.Space.m)
                }
                if let company = held.ownCompany, canOpen {
                    Button(held.ownTitle) { store.openCompany(company) }
                        .buttonStyle(BuildButtonStyle())
                        .padding(.top, MB.Space.m)
                        .accessibilityIdentifier("person-open")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("person-card")
        } else {
            HStack {
                Text("This person is not around right now.").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                if let close { closer(close) }
            }
        }
    }

    private func head(_ person: CityPerson, line: String, face: String?) -> some View {
        HStack(alignment: .center, spacing: MB.Space.l) {
            CityFace(art: CityFaces.art(face), name: person.name)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(person.name), \(person.age)").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            if let close { closer(close) }
        }
        .padding(.bottom, MB.Space.m)
    }

    private func closer(_ close: @escaping () -> Void) -> some View {
        Button(action: close) {
            MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Close")
        .accessibilityIdentifier("person-close")
    }

    private func line(icon: MBIcon, tint: Color, title: String, note: String) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
            HStack(spacing: MB.Space.l) {
                MBIconView(icon, size: MB.Icon.m, color: tint)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if !note.isEmpty { Text(note).mbText(.caption, color: MB.inkSoft) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.m)
            .accessibilityElement(children: .combine)
        }
    }
}

enum CityResidentWords {
    static func row(age: Int, job: String, note: String) -> String {
        ["Age \(age)", job.lowercased(), note].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func note(_ summary: CityPersonSummary) -> String {
        if let visit = summary.visits.first(where: { $0.companyID != nil }) { return visit.title.prefix(1).lowercased() + visit.title.dropFirst() }
        return summary.work != nil && summary.workNote.hasSuffix("on foot") ? "works nearby" : ""
    }

    static func mix(_ stages: [CityLifeStage]) -> String {
        let words: [(CityLifeStage, String)] = [(.worker, "working"), (.family, "in families"), (.older, "older"), (.student, "studying")]
        return words.compactMap { (stage: CityLifeStage, word: String) -> String? in
            let count: Int = stages.filter { $0 == stage }.count
            return count > 0 ? "\(count) \(word)" : nil
        }
        .joined(separator: ", ")
    }

    static func line(people: Int, shopping: Int) -> String {
        let live: String = Figures.counted(people, "person lives here.", "people live here.")
        return shopping == 0 ? live : live + " " + Figures.counted(shopping, "shops with you.", "shop with you.")
    }
}

struct CityResidentsSummary: ScreenSummary {
    struct Row: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var subtitle: String
        var face: String?
    }

    struct Home: Equatable, Sendable, Identifiable {
        var id: Int
        var title: String
        var rows: [Row]
        var faces: [String] = []
        var short = ""
        var names = ""
        var jobs = ""
        var note = ""
        var companyID: Int?
    }

    var homes: [Home] = []
    var line = ""
    var mix = ""
    var people = 0
    var regulars = 0

    static func make(_ e: GameEngine, placeID: String) -> CityResidentsSummary {
        let days: [PeopleDay] = e.cityPeopleDays(homeID: placeID)
        let people: [CityPerson] = days.map(\.person)
        let faces: [String: String] = CityPeopleFaces.keys(people)
        var shopping = 0
        var rows: [String: Row] = [:]
        var held: [String: CityPersonSummary] = [:]
        var maps: [String: CityNeighbourhood] = [:]
        for day in days {
            let one: CityPersonSummary = CityPersonSummary.make(e, day: day, maps: &maps)
            if one.ownCompany != nil { shopping += 1 }
            held[day.person.id] = one
            rows[day.person.id] = Row(id: day.person.id, name: day.person.name,
                                      subtitle: CityResidentWords.row(age: day.person.age, job: one.job, note: CityResidentWords.note(one)),
                                      face: faces[day.person.id])
        }
        let homes: [Home] = CityResidents.households(people).map { (household: CityHousehold) -> Home in
            let members: [CityPerson] = household.people
            var out = Home(id: household.id, title: household.title, rows: members.compactMap { rows[$0.id] })
            out.faces = members.compactMap { faces[$0.id] }
            out.short = members.count == 1 ? PlaceSentences.first(members[0].name) : household.title
            out.names = members.count == 1 ? "\(members[0].name), \(members[0].age)"
                : PlaceSentences.together(members.map { PlaceSentences.first($0.name) }) + " " + household.surname
            out.jobs = PlaceSentences.jobs(members.compactMap { held[$0.id]?.job })
            if let regular = members.first(where: { held[$0.id]?.ownCompany != nil }), let one = held[regular.id] {
                out.note = members.count == 1 ? "A regular at your \(one.ownTrade)" : "\(PlaceSentences.first(regular.name)) is a regular"
                out.companyID = one.ownCompany
            }
            return out
        }
        var out = CityResidentsSummary(homes: homes, line: CityResidentWords.line(people: people.count, shopping: shopping), mix: CityResidentWords.mix(people.map(\.stage)))
        out.people = people.count
        out.regulars = shopping
        return out
    }
}

struct HouseholdFaces: View {
    var faces: [String]
    var names: String
    var size: MBPortrait.Size = .m

    var body: some View {
        HStack(spacing: -MB.Space.m) {
            ForEach(Array(faces.prefix(2).enumerated()), id: \.offset) { (_: Int, face: String) in
                CityFace(art: CityFaces.art(face), name: names, size: size)
            }
            if faces.isEmpty { CityFace(art: nil, name: names, size: size) }
        }
        .accessibilityHidden(true)
    }
}

struct CityResidentsPage: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @State private var opened: Int?
    @State private var person: CityPersonRoute?

    var body: some View {
        let held: CityResidentsSummary? = store.summary("city.residents.\(placeID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityResidentsSummary in
            CityResidentsSummary.make(e, placeID: placeID)
        }
        let homes: [CityResidentsSummary.Home] = held?.homes ?? []
        let place: CityPlaceRead? = store.cityPlaceNow(placeID)
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let place {
                    CityPlacePicture(read: place, height: 190)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
                }
                if homes.isEmpty {
                    Text(PlaceSentences.lives(residents: 0, homes: 0, flats: false)).mbText(.body, color: MB.inkSoft)
                } else {
                    PlaceHeadline(title: PlaceSentences.headline(residents: held?.people ?? 0, homes: homes.count, flats: place?.place.kind == .house && homes.count > 2),
                                  sentence: PlaceSentences.relations(regulars: held?.regulars ?? 0))
                        .accessibilityIdentifier("residents-line")
                    BuildNote(text: held?.mix ?? "")
                    VStack(spacing: 0) {
                        ForEach(homes) { (home: CityResidentsSummary.Home) in household(home) }
                    }
                }
                PlaceLinkRow(icon: .info, title: "Place details", detail: "Size, price, good and bad", identifier: "residents-place") {
                    let parts: [String] = placeID.split(separator: ".").map(String.init)
                    if parts.count > 2 { store.push(.cityPlace(countryCode: parts[0], cityID: parts[1], placeID: placeID)) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbScreen(title: "Who lives here", subtitle: place?.place.address ?? "")
        .navigationDestination(item: $person) { (route: CityPersonRoute) in CityPersonPage(personID: route.id) }
    }

    private func household(_ home: CityResidentsSummary.Home) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                if home.rows.count == 1 { person = CityPersonRoute(id: home.rows[0].id) } else { opened = opened == home.id ? nil : home.id }
            } label: {
                HStack(spacing: MB.Space.m) {
                    HouseholdFaces(faces: home.faces, names: home.names)
                        .frame(width: 84, alignment: .leading)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(home.names).mbFace(16, 700, MB.ink).fixedSize(horizontal: false, vertical: true)
                        if !home.jobs.isEmpty { Text(home.jobs).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                        if !home.note.isEmpty { Text(home.note).mbFace(13, 700, MB.gain).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: MB.Space.s)
                    if let company = home.companyID { logo(company) }
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                        .rotationEffect(.degrees(home.rows.count > 1 && opened == home.id ? 90 : 0))
                }
                .padding(.vertical, MB.Space.m)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("household-\(home.id)")
            if opened == home.id && home.rows.count > 1 {
                ForEach(home.rows) { (row: CityResidentsSummary.Row) in resident(row) }
            }
        }
    }

    @ViewBuilder private func logo(_ companyID: Int) -> some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let look: BusinessLook = BusinessLook.of(e, co)
            LogoTile(logoID: look.logo, tradeID: co.type, hue: look.hue, mark: look.mark, size: 40)
        }
    }

    private func resident(_ row: CityResidentsSummary.Row) -> some View {
        Button {
            MBHaptics.play(.tick)
            person = CityPersonRoute(id: row.id)
        } label: {
            MBRow(title: row.name, subtitle: row.subtitle, chevron: true,
                  leading: { CityFace(art: CityFaces.art(row.face), name: row.name, size: .s) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("resident-\(row.id)")
    }
}

struct CityPersonRoute: Hashable, Identifiable {
    var id: String
}

struct CityPersonPage: View {
    var personID: String
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: CityPersonSummary? = store.summary("city.person.\(personID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityPersonSummary in
            CityPersonSummary.make(e, personID: personID)
        }
        MBScroll {
            if let held, let person = held.person {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    CityFace(art: CityFaces.art(held.face), name: person.name, size: .hero)
                        .scaleEffect(1.5)
                        .frame(maxWidth: .infinity)
                        .frame(height: 210)
                    PlaceHeadline(title: held.ownTrade.isEmpty ? "Lives on \(PlotWords.street(held.home))" : "A regular at your \(held.ownTrade)",
                                  sentence: PlaceSentences.about(name: person.name, age: person.age, job: held.job, street: PlotWords.street(held.home)))
                    day(held, name: PlaceSentences.first(person.name))
                    if let company = held.ownCompany, let name = store.engine?.state.company(company)?.name {
                        Button("Open \(name)") { store.openCompany(company) }
                            .buttonStyle(BuildButtonStyle())
                            .accessibilityIdentifier("person-open")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                BuildNote(text: "This person is not around right now.")
            }
        }
        .mbScreen(title: held?.person?.name ?? "Person", subtitle: held?.home ?? "")
        .accessibilityIdentifier("person-page")
    }

    private func day(_ held: CityPersonSummary, name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(name)\u{2019}s day").mbFace(17, 800).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                Text("A normal weekday").mbFace(13, 500, MB.inkSoft)
            }
            .padding(.bottom, MB.Space.xs)
            ForEach(held.visits) { (visit: CityPersonSummary.Visit) in
                line(company: visit.companyID, icon: visit.icon == 1 ? .cafe : .cart, title: visit.title, note: visit.note)
            }
            if let work = held.work { line(company: nil, icon: .building, title: work, note: held.workNote) }
            if held.visits.isEmpty { BuildNote(text: "No shops within reach yet.") }
        }
        .accessibilityIdentifier("person-card")
    }

    private func line(company: Int?, icon: MBIcon, title: String, note: String) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(spacing: MB.Space.m) {
                if let company, let e = store.engine, let co = e.state.company(company) {
                    let look: BusinessLook = BusinessLook.of(e, co)
                    LogoTile(logoID: look.logo, tradeID: co.type, hue: look.hue, mark: look.mark, size: 40)
                } else {
                    MBIconView(icon, size: MB.Icon.m, color: MB.inkSoft).frame(width: 40)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if !note.isEmpty { Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                if company != nil { Text("Yours").mbFace(12, 700, MB.brass) }
            }
            .padding(.vertical, MB.Space.m)
            .accessibilityElement(children: .combine)
        }
    }
}

extension GameStore {
    func cityPlaceNow(_ placeID: String) -> CityPlaceRead? {
        let parts: [String] = placeID.split(separator: ".").map(String.init)
        guard parts.count > 2 else { return nil }
        return cityMapSummary(CityKey(countryCode: parts[0], cityID: parts[1]))?.read?.place(placeID)
    }
}

struct CityWalkerCard: View {
    var selection: String
    var canOpen: Bool = true
    var close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let parts: [String] = selection.split(separator: "|").map(String.init)
        let people: [CityPerson] = parts.count == 3 ? store.engine?.cityResidents(homeID: parts[2]) ?? [] : []
        let index: Int = parts.count == 3 ? Int(parts[1]) ?? 0 : 0
        if people.isEmpty {
            HStack {
                Text("Someone passing through.").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Button("Close", action: close).buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        } else {
            CityPersonCard(personID: people[index % people.count].id, close: close, canOpen: canOpen)
        }
    }
}
