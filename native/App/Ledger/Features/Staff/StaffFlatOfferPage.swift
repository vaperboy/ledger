import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct HireFlatsSummary: ScreenSummary {
    var flats: CityHireFlats?
}

struct StaffFlatOfferPage: View {
    var companyID: Int
    var personID: Int
    var chosen: String?
    var offer: (String?, Int) -> Void
    @Environment(GameStore.self) private var store
    @State private var on = true
    @State private var picked: String?

    var body: some View {
        if let e = store.engine, let person = e.state.people[personID], let company = e.state.company(companyID),
           let flats = e.cityHireFlats(companyID: companyID, personID: personID),
           let ask = e.applicantAskPreview(personID: personID, companyID: companyID)?.ask {
            content(e, person: person, company: company, flats: flats, ask: ask)
        } else {
            MBEmptyState.nothingFound(title: "There is no flat to offer right now.")
        }
    }

    private func content(_ e: GameEngine, person: Person, company: Company, flats: CityHireFlats, ask: Double) -> some View {
        let currency: Currency = e.currency(for: company)
        let open: [CityFlatOffer] = flats.offers.filter { !$0.isFull }
        let flat: CityFlatOffer? = open.first { $0.placeID == (picked ?? chosen) } ?? open.first
        let with: Double = ask * Double(100 - (flat?.savedPercent ?? 0)) / 100
        let cost: Double = (flat?.rent ?? 0) - (ask - with)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.l) {
                CityFace(art: person.faceKey.map { MBArtKey.face($0) }, name: person.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(person.name).mbText(.storyTitle)
                    Text("Skill \(StaffProfile.stars(person.claimedSkill)) of \(StaffProfile.topStars). Lives \(flats.awayMinutes) min away.")
                        .mbText(.caption, color: MB.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)
            MBChoiceRow(title: "Offer a staff flat", subtitle: "They live there free. You must own the flat.", selected: on) { on.toggle() }
                .accessibilityIdentifier("flat-toggle")
            if on {
                ForEach(flats.offers) { (o: CityFlatOffer) in
                    MBChoiceRow(title: o.address, subtitle: "\(o.minutes) min to work, \(o.taken) of \(o.room) taken",
                                trailing: o.isFull ? "Full" : "\(o.room - o.taken) free", selected: o.placeID == flat?.placeID) {
                        if !o.isFull { picked = o.placeID }
                    }
                    .accessibilityIdentifier("flat-\(o.placeID)")
                }
                if let flat {
                    HStack {
                        Text("What changes").mbText(.name)
                        Spacer(minLength: MB.Space.s)
                        Text("with the flat").mbText(.caption, color: MB.inkSoft)
                    }
                    VStack(spacing: MB.Space.s) {
                        change("Pay they ask", currency.compact(ask), currency.compact(with))
                        change("Way to work", "\(flats.awayMinutes) min", "\(flat.minutes) min")
                        change("Rent you give up", currency.compact(0), currency.compact(flat.rent))
                    }
                    .padding(MB.Space.page)
                    .mbCard()
                    Text(cost > 0 ? "Good if you cannot find staff. Here it costs \(currency.compact(cost)) more a month than paying them."
                                  : "Here the flat saves you \(currency.compact(-cost)) a month.")
                        .mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: MB.Space.s) {
                Button("Pay only") { offer(nil, 0) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("flat-pay-only")
                Button("Offer with flat") { if let flat { offer(flat.placeID, flat.savedPercent) } }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(!on || flat == nil)
                    .accessibilityIdentifier("flat-offer")
            }
        }
    }

    private func change(_ label: String, _ before: String, _ after: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(label).mbText(.body)
            Spacer(minLength: MB.Space.s)
            Text(before).mbText(.body, color: MB.inkSoft).strikethrough()
            Text(after).mbText(.rowFigure)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(after), was \(before)")
    }
}
