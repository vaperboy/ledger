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

    static func art(_ person: CityPerson) -> MBArtKey? {
        art(name: person.name, age: person.age, key: person.id, country: String(person.id.prefix { $0 != "." }))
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

    static func make(_ e: GameEngine, personID: String) -> CityPersonSummary {
        guard let day = e.cityPersonCard(personID: personID) else { return CityPersonSummary() }
        var out = CityPersonSummary()
        out.person = day.person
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
            }
        }
        if let address = day.workAddress, let place = day.workplaceID {
            out.work = "Works at \(address)"
            let parts: [String] = place.split(separator: ".").map(String.init)
            if parts.count > 2, let read = e.cityMap(cityID: parts[1], countryCode: parts[0]),
               let distance = read.neighbourhood().metres(day.person.homeID, place) {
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
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: CityPersonSummary? = store.summary("city.person.\(personID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityPersonSummary in
            CityPersonSummary.make(e, personID: personID)
        }
        if let held, let person = held.person {
            VStack(alignment: .leading, spacing: 0) {
                head(person, line: held.line)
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

    private func head(_ person: CityPerson, line: String) -> some View {
        HStack(alignment: .center, spacing: MB.Space.l) {
            CityFace(art: CityFaces.art(person), name: person.name)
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

struct CityHousehold: Equatable, Identifiable {
    var id: String
    var family: String
    var people: [CityPerson]

    static func of(_ people: [CityPerson]) -> [CityHousehold] {
        var out: [CityHousehold] = []
        for person in people {
            let family: String = person.name.split(separator: " ").last.map(String.init) ?? person.name
            if out.last?.family == family {
                out[out.count - 1].people.append(person)
            } else {
                out.append(CityHousehold(id: person.id, family: family, people: [person]))
            }
        }
        return out
    }

    static func mix(_ people: [CityPerson]) -> String {
        let words: [(CityLifeStage, String)] = [(.worker, "working"), (.family, "in families"), (.older, "older"), (.student, "studying")]
        return words.compactMap { (stage: CityLifeStage, word: String) -> String? in
            let count: Int = people.filter { $0.stage == stage }.count
            return count > 0 ? "\(count) \(word)" : nil
        }
        .joined(separator: ", ")
    }
}

struct CityResidentsPage: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette
    @State private var shown: String?

    private static let jobsAsked = 24

    var body: some View {
        let people: [CityPerson] = store.engine?.cityResidents(homeID: placeID) ?? []
        let jobs: [String: String] = store.memo("city.residents.jobs.\(placeID).\(CityShared.shared.revision)") { (e: GameEngine) -> [String: String] in
            var out: [String: String] = [:]
            for person in people.prefix(Self.jobsAsked) { out[person.id] = e.cityPersonCard(personID: person.id)?.job.lowercased() }
            return out
        } ?? [:]
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if people.isEmpty {
                    Text("Nobody lives here yet.").mbText(.body, color: MB.inkSoft)
                } else {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(people.count == 1 ? "1 person" : "\(people.count) people").mbText(.pageTitle).accessibilityAddTraits(.isHeader)
                        Text(CityHousehold.mix(people)).mbText(.caption, color: MB.inkSoft)
                    }
                }
                ForEach(CityHousehold.of(people)) { (home: CityHousehold) in
                    household(home, jobs: jobs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbScreen(title: "Who lives here", subtitle: store.cityPlaceNow(placeID)?.place.address ?? "")
    }

    private func household(_ home: CityHousehold, jobs: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(home.people.count == 1 ? home.family : "The \(home.family) household").mbText(.name, color: MB.inkSoft)
            VStack(spacing: 0) {
                MBRowStack {
                    ForEach(home.people) { (person: CityPerson) in
                        VStack(alignment: .leading, spacing: MB.Space.s) {
                            Button { MBHaptics.play(.tick); shown = shown == person.id ? nil : person.id } label: {
                                MBRow(title: person.name, subtitle: [String(person.age), jobs[person.id]].compactMap { $0 }.joined(separator: ", "), chevron: true,
                                      leading: { CityFace(art: CityFaces.art(person), name: person.name, size: .s) }, trailing: { EmptyView() })
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("resident-\(person.id)")
                            if shown == person.id { CityPersonCard(personID: person.id) }
                        }
                    }
                }
            }
            .padding(.horizontal, MB.Space.m)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(palette.surface))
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
