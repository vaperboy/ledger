import SwiftUI
import GameCore
import Businesses
import Property
import Simulation

struct RegularsSummary: ScreenSummary {
    var footTraffic = false
    var read: PeopleRegularsRead?
    var jobs: [String: String] = [:]
    var days: [String: Int] = [:]
    var faces: [String: String] = [:]
    var hintHour: Int?
    var hintRole = ""

    static func make(_ e: GameEngine, company: Company) -> RegularsSummary {
        let kind: String = e.data.catalog[company.type]?.premisesKind ?? ""
        var out = RegularsSummary(footTraffic: Competition.isFootTraffic(kind))
        guard out.footTraffic, let read = e.cityShopRegulars(companyID: company.id) else { return out }
        out.read = read
        let shown: [CityPerson] = read.shown.filter(\.broughtFriend).prefix(3).map(\.person) + read.shownLost.prefix(3).map(\.person)
        for person in shown { out.jobs[person.id] = e.cityPersonCard(personID: person.id)?.job.lowercased() }
        for home in Set(shown.map(\.homeID)) {
            out.faces.merge(CityPeopleFaces.keys(e.cityResidents(homeID: home))) { first, _ in first }
        }
        for lost in read.shownLost.prefix(3) { out.days[lost.id] = e.daysSinceVisit(companyID: company.id, personID: lost.id) }
        if let hint = e.cityQueueHint(companyID: company.id) {
            out.hintHour = hint.hour
            out.hintRole = hint.role
        }
        return out
    }

    var reasons: [CityPersonReason] {
        let lost: [CityPersonReason: Int] = read?.lost ?? [:]
        return lost.keys.filter { (lost[$0] ?? 0) > 0 }.sorted { (lost[$0] ?? 0, $1.rawValue) > (lost[$1] ?? 0, $0.rawValue) }
    }
}

struct CustomersRegulars: View {
    var company: Company
    var jump: (CompanySection) -> Void
    @Environment(GameStore.self) private var store
    @State private var shown: String?

    private var key: CityKey { CityKey(countryCode: company.countryCode, cityID: company.cityID) }

    var body: some View {
        let held: RegularsSummary? = store.summary("regulars.\(company.id)") { (e: GameEngine) -> RegularsSummary in
            RegularsSummary.make(e, company: company)
        }
        if let held, held.footTraffic {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let read = held.read {
                    content(read, held: held)
                } else {
                    Text("Regulars").mbText(.pageTitle).accessibilityAddTraits(.isHeader)
                    Text("Open the Map tab to place this business and see who comes here.").mbText(.body, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("customers-regulars")
            .task { await CityShared.shared.load(key) }
        }
    }

    @ViewBuilder private func content(_ read: PeopleRegularsRead, held: RegularsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(read.count.countText("regular")).mbText(.dashFigure).accessibilityAddTraits(.isHeader)
            Text(subtitle(read)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("regulars-headline")
        let friendly: [PeopleRegular] = Array(read.shown.filter(\.broughtFriend).prefix(3))
        if !friendly.isEmpty {
            section("Told friends", trailing: read.friends.countText("new face"))
            MBRowStack {
                ForEach(friendly) { (regular: PeopleRegular) in
                    entry(regular.person, job: held.jobs[regular.person.id], face: held.faces[regular.person.id], note: "Told " + regular.friendNames.joined(separator: " and "),
                          trailing: "+\(regular.friendNames.count)", tint: MB.ink)
                }
            }
        }
        if read.lostCount > 0 {
            section("Stopped coming", trailing: read.lostCount.countText("person", plural: "people"))
            MBRowStack {
                ForEach(read.shownLost.prefix(3)) { (lost: PeopleLostRegular) in
                    entry(lost.person, job: held.jobs[lost.person.id], face: held.faces[lost.person.id], note: PeopleTuning.bundled.text(lost.reason), trailing: held.days[lost.person.id].map { since($0) } ?? "", tint: MB.loss)
                }
            }
            ForEach(held.reasons, id: \.self) { (reason: CityPersonReason) in
                bar(PeopleTuning.bundled.text(reason), count: read.lost[reason] ?? 0, of: read.lostCount)
            }
            fix(held.reasons.first, held: held)
        }
        if read.count == 0 && read.lostCount == 0 {
            Text("Nobody lives near enough to be a regular yet.").mbText(.body, color: MB.inkSoft)
        }
    }

    private func since(_ days: Int) -> String {
        if days < 14 { return days == 1 ? "1 day" : "\(days) days" }
        return "\(days / 7) weeks"
    }

    private func subtitle(_ read: PeopleRegularsRead) -> String {
        let happy: String = "\(read.happy) " + (read.happy == 1 ? "is happy." : "are happy.")
        return read.friends > 0 ? happy + " \(read.friends) of them brought a friend." : happy
    }

    private func section(_ title: String, trailing: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbText(.name).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            Text(trailing).mbText(.caption, color: MB.inkSoft)
        }
    }

    private func entry(_ person: CityPerson, job: String?, face: String?, note: String, trailing: String, tint: Color) -> some View {
        let title: String = "\(person.name), \(person.age)" + (job.map { ", " + $0 } ?? "")
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { MBHaptics.play(.tick); shown = shown == person.id ? nil : person.id } label: {
                MBRow(title: title, subtitle: note,
                      leading: { CityFace(art: CityFaces.art(face), name: person.name) },
                      trailing: { Text(trailing).mbText(.rowFigure, color: tint) })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("regular-\(person.id)")
            if shown == person.id { CityPersonCard(personID: person.id, underRow: true) }
        }
    }

    private func bar(_ title: String, count: Int, of total: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(count)").mbText(.rowFigure, color: MB.ink)
            }
            Capsule().fill(MB.hair).frame(height: 8).overlay(alignment: .leading) {
                GeometryReader { (geo: GeometryProxy) in
                    Capsule().fill(MB.loss).frame(width: geo.size.width * CGFloat(count) / CGFloat(max(1, total)))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func fix(_ reason: CityPersonReason?, held: RegularsSummary) -> some View {
        switch reason {
        case .queue: action(held.hintHour.map { "Add a \(held.hintRole) at \($0):00" } ?? "Add staff for the queue", .staff)
        case .price: action("Look at your prices", .salesMarket)
        case .closed: action("See your opening hours", .operations)
        default: EmptyView()
        }
    }

    private func action(_ title: String, _ section: CompanySection) -> some View {
        Button(title) { jump(section) }
            .buttonStyle(MBPrimaryButtonStyle())
            .accessibilityIdentifier("regulars-fix")
    }
}
