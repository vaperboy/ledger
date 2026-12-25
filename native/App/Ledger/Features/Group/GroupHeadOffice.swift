import SwiftUI
import GameCore
import Businesses
import Simulation
import LateGame

enum HeadOfficeWords {
    static let assistant = "pa"

    static func briefing(_ choice: String) -> String {
        switch choice {
        case "week": return "Weekly"
        case "month": return "Monthly"
        default: return "None"
        }
    }

    static func picture(desks: Int) -> MBArtKey {
        let size: String = desks <= 6 ? "small" : (desks <= 12 ? "medium" : (desks <= 40 ? "large" : "xlarge"))
        return .file("premises.office-\(size).1")
    }

    static func signed(_ value: Double, _ money: (Double) -> String) -> String {
        (value >= 0 ? "+" : "\u{2212}") + money(abs(value))
    }

    static func question(_ role: String) -> String {
        switch role {
        case Directors.finance: return "Who should watch your money?"
        case Directors.people: return "Who should look after your people?"
        case assistant: return "Who should be your right hand?"
        default: return "Who should find your premises?"
        }
    }

    static func saves(_ role: String) -> String {
        switch role {
        case Directors.finance: return "Cuts big-group cost and accountant fees"
        case Directors.people: return "Fewer quit, lower big-group cost"
        case assistant: return "Every decision waits one more week, briefings, and answers for you"
        default: return "Less rent, lower big-group cost"
        }
    }

    static func stars(_ count: Int) -> String {
        String(repeating: "\u{2605}", count: count) + String(repeating: "\u{2606}", count: max(0, 5 - count))
    }
}

struct HeadOfficeSeat: Identifiable, Hashable {
    var role: String
    var id: String { role }
}

struct GroupHeadOfficePage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    @State private var hiring: HeadOfficeSeat?
    @State private var holding: HeadOfficeSeat?
    @State private var choosing = false
    @State private var showsCurve = false
    @State private var showsRightHand = false

    var body: some View {
        let read: GroupOfficeRead? = store.memo("groupOffice") { (e: GameEngine) -> GroupOfficeRead in e.groupOffice() }
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: "Head office", detail: read?.office?.cityName ?? engine.groupName) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let read {
                    hero(read, look)
                    savings(read, look)
                    seats(read, look)
                    rightHandRow(look)
                    cost(read, look)
                    officeRow(read, look)
                }
            }
        }
        .navigationDestination(item: $hiring) { (s: HeadOfficeSeat) in GroupDirectorHirePage(role: s.role) }
        .navigationDestination(item: $holding) { (s: HeadOfficeSeat) in GroupDirectorPage(role: s.role) }
        .navigationDestination(isPresented: $choosing) { GroupOfficePickerPage() }
        .navigationDestination(isPresented: $showsRightHand) { GroupRightHandPage() }
    }

    private func rightHandRow(_ look: PlayerLook) -> some View {
        let hand: Headquarters.RightHand? = engine.rightHand
        let name: String = hand.flatMap { engine.state.people[$0.personID]?.name } ?? "Right hand"
        let detail: String = hand == nil ? HeadOfficeWords.saves(HeadOfficeWords.assistant) + ". About " + store.amount(Headquarters.goingRate(role: HeadOfficeWords.assistant, state: engine.state, data: engine.data)) + " a month"
            : (hand?.decidesForYou == true ? "Your right hand. Answers for you when you do not." : "Your right hand. Leaves every answer to you.")
        return Button {
            MBHaptics.play(.tick)
            if hand == nil { hiring = HeadOfficeSeat(role: HeadOfficeWords.assistant) } else { showsRightHand = true }
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(.team, size: MB.Icon.m, color: look.accent)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).mbText(.name, color: look.ink)
                    Text(detail).mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: look.soft)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("head-office-right-hand")
    }

    private func hero(_ read: GroupOfficeRead, _ look: PlayerLook) -> some View {
        MBArt(HeadOfficeWords.picture(desks: read.office?.desks ?? 40))
            .frame(height: 170)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .overlay(alignment: .bottom) {
                if read.office != nil {
                    Text("Your head office")
                        .mbText(.buttonS, color: look.buttonInk)
                        .padding(.horizontal, MB.Space.m)
                        .padding(.vertical, MB.Space.xs)
                        .background(Capsule().fill(look.button))
                        .padding(.bottom, MB.Space.m)
                }
            }
            .accessibilityHidden(true)
    }

    private func savings(_ read: GroupOfficeRead, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Directors save you each month").mbText(.body, color: look.soft)
            HStack(spacing: MB.Space.m) {
                Text(HeadOfficeWords.signed(read.savedMonthly) { (v: Double) -> String in store.amount(v) })
                    .mbText(.pageFigure, color: look.money(read.savedMonthly))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer(minLength: MB.Space.s)
                if let office = read.office {
                    Button {
                        MBHaptics.play(.tick)
                        showOnMap(office)
                    } label: {
                        Text("On the map").mbText(.button, color: look.buttonInk).padding(.horizontal, MB.Space.l).frame(minHeight: MB.Space.touch)
                            .background(Capsule().fill(look.button))
                    }
                    .buttonStyle(MBScalePressStyle(scale: 0.96))
                    .accessibilityIdentifier("head-office-map")
                }
            }
            Text(note(read)).mbText(.caption, color: look.ink).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("head-office-savings")
    }

    private func note(_ read: GroupOfficeRead) -> String {
        guard read.seatsOpen else { return "Director seats open when you run more than \(read.seatsAbove) companies. You have \(read.companies)." }
        let free: Int = read.freeSeats
        let seats: String = free == 0 ? "Every seat is filled." : (free == 1 ? "1 seat is free." : "\(free) seats are free.")
        return "After their pay and the office rent. " + seats
    }

    private func showOnMap(_ office: OfficeSiteRead) {
        if let place = office.placeID {
            store.push(.cityPlace(countryCode: office.countryCode, cityID: office.cityID, placeID: place))
        } else {
            store.push(.cityStreet(countryCode: office.countryCode, cityID: office.cityID))
        }
    }

    private func seats(_ read: GroupOfficeRead, _ look: PlayerLook) -> some View {
        VStack(spacing: 0) {
            ForEach(read.seats) { (seat: DirectorSeatRead) in
                Button {
                    MBHaptics.play(.tick)
                    if seat.holderID != nil { holding = HeadOfficeSeat(role: seat.role) } else { hiring = HeadOfficeSeat(role: seat.role) }
                } label: {
                    seatLine(seat, read, look)
                }
                .buttonStyle(MBPressStyle())
                .disabled(!seat.unlocked)
                .accessibilityIdentifier("director-seat-" + seat.role)
            }
        }
    }

    private func seatLine(_ seat: DirectorSeatRead, _ read: GroupOfficeRead, _ look: PlayerLook) -> some View {
        HStack(spacing: MB.Space.m) {
            if seat.holderID != nil {
                MBPortrait(face: seat.faceKey.map { MBArtKey.face($0) }, name: seat.holderName, mood: nil, size: .m, label: seat.holderName, ring: .none)
            } else {
                ZStack {
                    Circle().strokeBorder(look.soft, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    MBIconView(seat.unlocked ? .plus : .lock, size: MB.Icon.m, color: look.soft)
                }
                .frame(width: 48, height: 48)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(seat.holderID == nil ? seat.title : seat.holderName + ", " + seat.title.lowercased()).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                Text(seat.holderID == nil ? HeadOfficeWords.saves(seat.role) : HeadOfficeWords.saves(seat.role) + ". Pay " + store.amount(seat.wage))
                    .mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
            }
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: 0) {
                if seat.holderID != nil {
                    Text(HeadOfficeWords.signed(seat.saves) { (v: Double) -> String in store.amount(v) }).mbText(.name, color: look.money(seat.saves))
                    Text("a month").mbText(.caption, color: look.soft)
                } else {
                    Text(seat.unlocked ? "Hire" : "Locked").mbText(.name, color: seat.unlocked ? look.accent : look.soft)
                    if seat.unlocked, let best = engine.directorCandidates(role: seat.role).map(\.keeps).max() {
                        Text("about " + HeadOfficeWords.signed(best) { (v: Double) -> String in store.amount(v) }).mbText(.caption, color: look.soft)
                    }
                }
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: MB.Space.row)
        .contentShape(Rectangle())
        .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func cost(_ read: GroupOfficeRead, _ look: PlayerLook) -> some View {
        if read.companies > read.seatsAbove {
            Button {
                MBHaptics.play(.select)
                withAnimation(MBMotion.enter) { showsCurve.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                HStack {
                    Text("Extra cost of being big").mbText(.body, color: look.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(store.amount(read.extraMonthly) + " a month").mbText(.name, color: look.ink)
                }
                Text("\(read.companies) companies: \((read.extraRate * 100).formatted(.number.precision(.fractionLength(0...1))))\u{2009}% more to run")
                    .mbText(.caption, color: look.soft)
            }
                .padding(MB.Space.card)
                .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityValue(showsCurve ? "Details shown" : "")
            .accessibilityIdentifier("head-office-cost")
            if showsCurve { GroupRunningCostCard(look: look) }
        }
    }

    private func officeRow(_ read: GroupOfficeRead, _ look: PlayerLook) -> some View {
        let title: String = read.office.map { (o: OfficeSiteRead) -> String in "\(o.tierName), \(o.desks) desks" } ?? "Get an office"
        let detail: String = read.office.map { (o: OfficeSiteRead) -> String in
            let rent: String = o.own ? "Your own, no rent" : "Rent " + store.amount(o.rentMonthly) + " a month"
            return o.address.isEmpty ? rent : o.address + ". " + rent
        } ?? "Directors sit in a rented office or a building of your own"
        return Button {
            MBHaptics.play(.tick)
            choosing = true
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(.building, size: MB.Icon.m, color: look.accent)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.name, color: look.ink)
                    Text(detail).mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: look.soft)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("head-office-office")
    }
}

struct GroupOfficePickerPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: "Office", detail: store.engine?.groupName ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if let e = store.engine {
                    let current: String = e.officeTier?.id ?? ""
                    let ownID: Bool = e.ownOffices().contains { (o: OwnOfficeRead) -> Bool in o.current }
                    ForEach(e.officeTiers.filter { (t: Headquarters.Tier) -> Bool in t.id != "home" }) { (t: Headquarters.Tier) in
                        row(title: "\(t.name), \(t.desks) desks", detail: "Rent \(store.amount(e.officeRent(tier: t))) a month", on: !ownID && current == t.id,
                            identifier: "office-tier-" + t.id, look: look) { rent(t.id) }
                    }
                    ForEach(e.ownOffices()) { (o: OwnOfficeRead) in
                        row(title: "Your building in \(o.cityName)", detail: "\(o.desks) desks, no rent", on: o.current, identifier: "office-own-\(o.id)", look: look) { own(o.id) }
                    }
                }
            }
        }
    }

    private func row(title: String, detail: String, on: Bool, identifier: String, look: PlayerLook, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.name, color: look.ink)
                    Text(detail).mbText(.caption, color: look.soft)
                }
                Spacer(minLength: MB.Space.s)
                if on { MBIconView(.check, size: MB.Icon.m, color: look.accent) }
            }
            .padding(MB.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(on)
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier(identifier)
    }

    private func rent(_ tier: String) {
        finish(store.act { (e: inout GameEngine) -> Headquarters.RentResult in e.rentOffice(tier: tier) })
    }

    private func own(_ building: Int) {
        finish(store.act { (e: inout GameEngine) -> Headquarters.RentResult in e.useOwnOffice(buildingID: building) })
    }

    private func finish(_ result: Headquarters.RentResult?) {
        switch result {
        case .ok:
            MBHaptics.play(.sealThud)
            store.show("The head office moved in.", tone: "good")
            dismiss()
        case .desks:
            store.show("Too few desks for the people in the office.", tone: "warn")
        case .notEnoughCash:
            store.show("Not enough money for the first month.", tone: "warn")
        default:
            break
        }
    }
}

struct GroupDirectorPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var role: String

    var body: some View {
        let look: PlayerLook = PlayerLook.current(store)
        let seat: DirectorSeatRead? = store.engine?.groupOffice().seats.first { (s: DirectorSeatRead) -> Bool in s.role == role }
        LookPage(title: seat?.title ?? "Director", detail: store.engine?.groupName ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let seat, let person = seat.holderID {
                    HStack(spacing: MB.Space.m) {
                        MBPortrait(face: seat.faceKey.map { MBArtKey.face($0) }, name: seat.holderName, mood: nil, size: .l, label: seat.holderName, ring: .none)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(seat.holderName).mbText(.cardTitle, color: look.ink)
                            Text("Pay \(store.amount(seat.wage)) a month").mbText(.body, color: look.soft)
                        }
                    }
                    Text(seat.what).mbText(.body, color: look.ink).fixedSize(horizontal: false, vertical: true)
                    Text("Saves \(store.amount(seat.saves)) a month").mbText(.name, color: look.money(seat.saves))
                    MBConfirmButton(title: "Let \(seat.holderName) go", doneTitle: "Gone", tone: .danger, identifier: "director-let-go") {
                        _ = store.act { (e: inout GameEngine) -> Bool in e.letDirectorGo(personID: person) }
                        dismiss()
                    }
                }
            }
        }
    }
}

struct GroupDirectorHirePage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var role: String
    @State private var picked: Int?

    var body: some View {
        let look: PlayerLook = PlayerLook.current(store)
        let title: String = store.engine?.officeRoles.first { (r: Headquarters.Role) -> Bool in r.id == role }?.title ?? "Director"
        let room: Headquarters.RoomResult = store.engine?.directorRoom(role: role) ?? .bad
        let people: [DirectorCandidateRead] = store.engine?.directorCandidates(role: role) ?? []
        let chosen: DirectorCandidateRead? = people.first { (p: DirectorCandidateRead) -> Bool in p.id == picked } ?? people.first
        LookPage(title: title, detail: store.engine?.groupName ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(HeadOfficeWords.question(role)).mbText(.cardTitle, color: look.ink).fixedSize(horizontal: false, vertical: true)
                Text(role == HeadOfficeWords.assistant ? HeadOfficeWords.saves(role) + ". Better skill decides better, and costs more." : "Better skill saves more, and costs more.")
                    .mbText(.body, color: look.soft).fixedSize(horizontal: false, vertical: true)
                if room == .ok {
                    ForEach(people) { (p: DirectorCandidateRead) in card(p, on: p.id == chosen?.id, look: look) }
                    if let chosen {
                        Button {
                            MBHaptics.play(.tick)
                            talk(chosen, title: title)
                        } label: {
                            Text("Talk pay with \(chosen.name.split(separator: " ").first.map(String.init) ?? chosen.name)").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("director-talk")
                    } else {
                        Text("Nobody in your network this month.").mbText(.body, color: look.soft)
                    }
                    Button("Advertise the post") { find(paid: true) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("director-advertise")
                } else {
                    Text(blocked(room)).mbText(.body, color: look.ink).fixedSize(horizontal: false, vertical: true)
                    if room == .office || room == .homeoffice || room == .desks {
                        NavigationLink { GroupOfficePickerPage() } label: { Text("Get an office").frame(maxWidth: .infinity) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                            .accessibilityIdentifier("director-get-office")
                    }
                }
            }
        }
        .task(id: room) {
            if room == .ok && people.isEmpty { find(paid: false) }
        }
    }

    private func blocked(_ room: Headquarters.RoomResult) -> String {
        switch room {
        case .office, .homeoffice: return "A director needs an office first."
        case .desks: return "There is no free desk. Take a bigger office."
        case .locked: return "This seat opens when you run more than 10 companies."
        case .have: return "This seat is filled."
        default: return "This seat cannot be filled now."
        }
    }

    private func find(paid: Bool) {
        let found: Bool = store.act { (e: inout GameEngine) -> Bool in e.findDirectors(role: role, paid: paid) } ?? false
        if paid && !found { store.show("Not enough money to advertise.", tone: "warn") }
    }

    private func talk(_ person: DirectorCandidateRead, title: String) {
        let request = HireRequest(post: .office(role: role), companyID: nil, personID: person.id, roleTitle: title, onHired: { dismiss() })
        store.push(.hireTalk(request))
    }

    private func card(_ p: DirectorCandidateRead, on: Bool, look: PlayerLook) -> some View {
        Button {
            MBHaptics.play(.tick)
            picked = p.id
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.m) {
                    MBPortrait(face: p.faceKey.map { MBArtKey.face($0) }, name: p.name, mood: nil, size: .m, label: p.name, ring: .none)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(p.name).mbText(.name, color: look.ink)
                        Text("Age \(p.age), \(p.experienceYears) years of experience").mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
                        Text(HeadOfficeWords.stars(p.stars)).mbText(.caption, color: look.accent).accessibilityLabel("\(p.stars) of 5")
                    }
                    Spacer(minLength: MB.Space.s)
                    PickMark(on: on, look: look)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: MB.Space.l) { figures(p, look) }
                    VStack(alignment: .leading, spacing: MB.Space.s) { figures(p, look) }
                }
            }
            .padding(MB.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(on ? look.accent : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("director-candidate-\(p.id)")
    }

    @ViewBuilder private func figures(_ p: DirectorCandidateRead, _ look: PlayerLook) -> some View {
        figure(store.amount(p.wage), "pay a month", look.ink, look)
        if role != HeadOfficeWords.assistant {
            figure(store.amount(p.saves), "saves a month", look.ink, look)
            figure(HeadOfficeWords.signed(p.keeps) { (v: Double) -> String in store.amount(v) }, "you keep", look.money(p.keeps), look)
        }
    }

    private func figure(_ value: String, _ words: String, _ color: Color, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbText(.name, color: color).lineLimit(1).mbFixedUnlessLarge()
            Text(words).mbText(.caption, color: look.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GroupRightHandPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss

    static let briefings = ["week", "month", "off"]

    var body: some View {
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: "Right hand", detail: store.engine?.groupName ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let e = store.engine, let hand = e.rightHand, let person = e.state.people[hand.personID] {
                    HStack(spacing: MB.Space.m) {
                        MBPortrait(face: person.faceKey.map { MBArtKey.face($0) }, name: person.name, mood: nil, size: .l, label: person.name, ring: .none)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(person.name).mbText(.cardTitle, color: look.ink)
                            Text("Every decision waits one more week.").mbText(.body, color: look.soft)
                        }
                    }
                    Text("When you do not answer").mbText(.name, color: look.ink)
                    MBSegmented(selection: Binding<Bool>(get: { hand.decidesForYou }, set: { decide($0) }), items: [true, false],
                                title: { $0 ? "They answer" : "Nobody answers" }, label: "When you do not answer", identifier: { $0 ? "right-hand-decides" : "right-hand-leaves" })
                    Text("Briefing on what waits, losses, empty shelves and cash").mbText(.name, color: look.ink).fixedSize(horizontal: false, vertical: true)
                    MBSegmented(selection: Binding<String>(get: { hand.briefing }, set: { brief($0) }), items: Self.briefings,
                                title: { HeadOfficeWords.briefing($0) }, label: "Briefing", identifier: { "right-hand-briefing-\($0)" })
                    MBConfirmButton(title: "Let \(person.name) go", doneTitle: "Gone", tone: .danger, identifier: "right-hand-let-go") {
                        _ = store.act { (e: inout GameEngine) -> Bool in e.letDirectorGo(personID: hand.personID) }
                        dismiss()
                    }
                }
            }
        }
    }

    private func decide(_ on: Bool) {
        _ = store.settle(store.act { (e: inout GameEngine) -> SettingResult in e.setRightHand(decidesForYou: on) },
                         on ? "They answer when you do not." : "Every answer is left to you.")
    }

    private func brief(_ choice: String) {
        _ = store.settle(store.act { (e: inout GameEngine) -> SettingResult in e.setRightHand(briefing: choice) },
                         "Briefing: \(HeadOfficeWords.briefing(choice).lowercased()).")
    }
}
