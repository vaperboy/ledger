import SwiftUI
import Countries
import GameCore
import LateGame
import Businesses
import OnlineLogic
import Simulation

enum EventWords {
    static func title(_ kind: String) -> String {
        switch kind {
        case "tradeFair": return "Trade fair"
        case "raceDay": return "Race day"
        case "gala": return "Gala"
        default: return kind
        }
    }

    static func date(_ day: String) -> String {
        EventDays.date(day)?.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.wide).day().month(.wide)) ?? day
    }

    static func boost(_ day: String) -> String {
        "\(Figures.percent(LateTuning.bundled.events.eventDayFootfall, decimals: 0)) more customers every day you play on \(date(day))"
    }

    static func when(_ day: String) -> String {
        let ahead: Int = EventDays.ahead(day)
        if ahead > 0 { return "In " + RealTimeWords.days(ahead) }
        guard ahead == 0, let date = EventDays.date(day) else { return "Over" }
        return "On now, " + RealTimeWords.day(date, timeZone: .gmt)
    }

    @MainActor static func cityName(_ key: CityKey, store: GameStore) -> String {
        store.engine?.homeCities(countryCode: key.countryCode).first { $0.id == key.cityID }?.name ?? key.cityID.capitalized
    }
}

struct EventPoster: View {
    var kind: String
    var colour: Int
    var line: String
    var foot: String
    var titleFirst = false

    var body: some View {
        VStack(spacing: MB.Space.s) {
            Text(line).mbFace(13, 700, LateGameTones.posterInk).multilineTextAlignment(.center)
            if titleFirst { name }
            if let composer = BuildingComposer.bundled, let art = composer.firm("stadium", side: 4) {
                BuildingPicture(art: art, height: 110)
            }
            if !titleFirst { name }
            Text(foot).mbFace(12, 600, LateGameTones.posterInk).multilineTextAlignment(.center)
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(LateGameTones.poster(colour)))
        .rotationEffect(.degrees(-1.2))
        .padding(.horizontal, MB.Space.l)
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(EventWords.title(kind)).mbFace(30, 800, LateGameTones.posterInk).multilineTextAlignment(.center)
    }
}

struct CityEventsPage: View {
    var key: CityKey
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var chosen: String?
    @State private var hosting = false

    var body: some View {
        let shelf: LandmarkShelf = LandmarkShelf.shared
        let events: [CityEventRow] = (shelf.events[key.text] ?? []).filter { EventDays.ahead($0.day) >= 0 }
        MBTaskPage(title: "Events", subtitle: EventWords.cityName(key, store: store)) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let why = shelf.failed[key.text] {
                    MBEmptyState.error(title: why, retry: { Task { await shelf.load(key, store: store, online: online) } })
                } else if !shelf.loaded(key) {
                    MBSkeletonCard(kind: .hero)
                } else {
                    if events.isEmpty { MBEmptyState.nothingYet(title: "No events in this city yet") }
                    ForEach(events) { (e: CityEventRow) in
                        Button {
                            MBHaptics.play(.tick)
                            chosen = e.id
                        } label: {
                            EventPoster(kind: e.kind, colour: e.colour, line: EventWords.date(e.day) + ", " + e.place, foot: "Hosted by " + (e.mine ? "you" : e.host))
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("event-\(e.id)")
                    }
                    Button("Host an event") { hosting = true }
                        .buttonStyle(MBPrimaryButtonStyle())
                        .accessibilityIdentifier("event-host")
                }
            }
        }
        .task { await shelf.load(key, store: store, online: online) }
        .navigationDestination(item: $chosen) { (id: String) in EventPage(key: key, id: id) }
        .navigationDestination(isPresented: $hosting) { HostEventPage(key: key) }
    }
}

struct HostEventPage: View {
    var key: CityKey
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @State private var kind: String = "tradeFair"
    @State private var colour = 0
    @State private var ahead = 14
    @State private var stands = 40
    @State private var requestKey = RequestKey.make()
    @State private var working = false
    @State private var message: String?
    @State private var pending: PendingAction?

    private var rules: LateTuning.Events { LateTuning.bundled.events }
    private var cost: Double { Double(rules.kinds[kind]?.cost ?? 0) }
    private var mostStands: Int {
        let stadium: Bool = (LandmarkShelf.shared.rows[key.text] ?? []).contains { $0.kind == "stadium" && $0.status == "open" }
        let most: Int = rules.kinds[kind]?.stands ?? 1
        return stadium ? most : min(most, rules.stadiumAboveStands)
    }

    private var place: String {
        let city: String = EventWords.cityName(key, store: store)
        let stadium: Bool = (LandmarkShelf.shared.rows[key.text] ?? []).contains { $0.kind == "stadium" && $0.status == "open" }
        return stadium ? "\(city) Stadium" : "\(city) town square"
    }

    var body: some View {
        let count: Int = min(stands, mostStands)
        let day: String = EventDays.after(ahead)
        MBTaskPage(title: "Host an event", subtitle: EventWords.cityName(key, store: store)) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                EventPoster(kind: kind, colour: colour, line: EventWords.date(day) + ", " + place, foot: "Free stands for new companies")
                MBSegmented(selection: $kind, items: ["tradeFair", "raceDay", "gala"], title: { (k: String) -> String in EventWords.title(k) }, style: .tabs, label: "Kind of event")
                HStack(spacing: MB.Space.s) {
                    ForEach(0..<LateGameTones.shown, id: \.self) { (i: Int) in
                        Button {
                            MBHaptics.play(.tick)
                            colour = i
                        } label: {
                            Circle().fill(LateGameTones.poster(i)).frame(width: 30, height: 30)
                                .overlay { if i == colour { Circle().stroke(MB.ink, lineWidth: 2).frame(width: 38, height: 38) } }
                                .frame(width: MB.Space.touch, height: MB.Space.touch)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityLabel("Colour \(i + 1)")
                        .accessibilityAddTraits(i == colour ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
                MBHairline()
                HStack {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        RealTimeLabel(EventWords.date(day), role: .name, color: MB.ink)
                        Text("\(rules.minDaysAhead) to \(RealTimeWords.days(rules.maxDaysAhead)) ahead").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    stepper(label: "Day", less: { ahead = max(rules.minDaysAhead, ahead - 1) }, more: { ahead = min(rules.maxDaysAhead, ahead + 1) })
                }
                MBHairline()
                HStack {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("\(count) stands").mbText(.name)
                        Text("More than \(rules.stadiumAboveStands) needs the stadium").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    stepper(label: "Stands", less: { stands = max(1, count - 1) }, more: { stands = min(mostStands, count + 1) })
                }
                Button("Host it for " + store.compact(cost)) { confirm(count: count, day: day) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(working)
                    .accessibilityIdentifier("event-host-confirm")
                if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                Text("Stand fees can pay back up to what it cost, never more. One event every \(RealTimeWords.days(rules.hostEveryDays)).")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .mbConfirm($pending)
        .onChange(of: kind) { _, _ in stands = mostStands }
    }

    private func stepper(label: String, less: @escaping () -> Void, more: @escaping () -> Void) -> some View {
        HStack(spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.select)
                less()
            } label: {
                MBIconView(.minus, size: MB.Icon.m, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
            }
            .accessibilityLabel("\(label), less")
            Button {
                MBHaptics.play(.select)
                more()
            } label: {
                MBIconView(.plus, size: MB.Icon.m, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
            }
            .accessibilityLabel("\(label), more")
        }
        .buttonStyle(MBPressStyle())
    }

    private func confirm(count: Int, day: String) {
        let plan = HostedEventPlan(country: key.countryCode, city: key.cityID, kind: kind, colour: colour, place: place, day: day, stands: count)
        pending = PendingAction(title: "Host a \(EventWords.title(kind).lowercased())?", message: "You pay " + store.compact(cost) + " now.",
                                button: "Host it", amount: cost, currency: store.engine?.homeCurrency) {
            working = true
            Task {
                switch await EventActions.host(plan, key: requestKey, store: store, online: online) {
                case .success:
                    MBHaptics.play(.sealThud)
                    await LandmarkShelf.shared.load(key, store: store, online: online)
                    dismiss()
                case .failure(let error):
                    if error != .timedOut && error != .offline && error != .busy { requestKey = RequestKey.make() }
                    message = error.errorDescription
                }
                working = false
            }
        }
    }
}

struct EventPage: View {
    var key: CityKey
    var id: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var company = ""
    @State private var requestKey = RequestKey.make()
    @State private var working = false
    @State private var message: String?
    @State private var pending: PendingAction?

    var body: some View {
        let event: CityEventRow? = LandmarkShelf.shared.events[key.text]?.first { $0.id == id }
        MBTaskPage(title: event.map { EventWords.title($0.kind) } ?? "Event", subtitle: event.map { EventWords.when($0.day) } ?? "") {
            if let event {
                content(event)
            } else {
                MBEmptyState.nothingFound(title: "This event is over")
            }
        }
        .mbConfirm($pending)
    }

    private func content(_ event: CityEventRow) -> some View {
        let fresh: Bool = event.youAreNew ?? store.engine?.newPlayerProtection.active ?? false
        let standing: Bool = event.taken.contains { $0.mine }
        let fee: Double = event.yourFee ?? (fresh ? 0 : event.fee)
        let companies: [Company] = (store.engine?.state.companies ?? []).filter { $0.status == .open }
        let selected: String = companies.contains { "own.\($0.id)" == company } ? company : companies.first.map { "own.\($0.id)" } ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            EventPoster(kind: event.kind, colour: event.colour, line: EventWords.date(event.day) + ", " + event.place, foot: "Hosted by " + (event.mine ? "you" : event.host), titleFirst: true)
            Text(event.mine ? "Your event" : standing ? "You have a stand" : fee == 0 ? "Your stand is free" : "A stand costs " + store.compact(fee)).mbText(.dashFigure)
            if fresh && !standing && !event.mine { Text("You are a new company, so you choose first.").mbText(.body, color: MB.inkSoft) }
            MBHairline()
            fact(.cart, "Your own stand on the day", "Watch visitors stop at it")
            MBHairline()
            fact(.clock, "A busy day for the whole city", EventWords.boost(event.day))
            MBHairline()
            HStack {
                Text("\(event.taken.count) of \(event.stands) stands taken").mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(store.compact(event.fee) + " for others").mbText(.caption, color: MB.inkSoft)
            }
            MBProgressBar(fraction: event.stands > 0 ? Double(event.taken.count) / Double(event.stands) : 0, height: 7)
            ForEach(event.taken) { (s: EventStandRow) in stand(event, s) }
            if !event.mine && !standing && EventDays.ahead(event.day) >= 0 {
                if companies.count > 1 {
                    ForEach(companies, id: \.id) { (c: Company) in
                        MBChoiceRow(title: c.name, selected: selected == "own.\(c.id)") { company = "own.\(c.id)" }
                    }
                }
                Button(fee == 0 ? "Take a free stand" : "Take a stand for " + store.compact(fee)) { take(event, company: selected, fee: fee) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(working || selected.isEmpty || event.taken.count >= event.stands)
                    .accessibilityIdentifier("event-take-stand")
                if selected.isEmpty { Text("You need a company to take a stand.").mbText(.caption, color: MB.inkSoft) }
            }
            if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func fact(_ icon: MBIcon, _ title: String, _ detail: String) -> some View {
        MBRow(title: title, subtitle: detail, leading: { MBIconView(icon, size: MB.Icon.l, color: MB.brass) }, trailing: { EmptyView() })
    }

    private func stand(_ event: CityEventRow, _ s: EventStandRow) -> some View {
        HStack(spacing: MB.Space.s) {
            MBRow(title: s.name, subtitle: "\(s.visitors) visitors")
            if !s.mine && EventDays.ahead(event.day) == 0 {
                Button("Visit") {
                    Task {
                        try? await online.service.visitStand(event: event.id, owner: s.owner)
                        await LandmarkShelf.shared.load(key, store: store, online: online)
                    }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .frame(minHeight: MB.Space.touch)
            }
        }
    }

    private func take(_ event: CityEventRow, company chosen: String, fee: Double) {
        pending = PendingAction(title: "Take a stand?", message: fee == 0 ? "It is free for you." : "You pay " + store.compact(fee) + " now.",
                                button: "Take it", alwaysAsk: true, amount: fee, currency: store.engine?.homeCurrency) {
            working = true
            Task {
                switch await EventActions.takeStand(event: event.id, companyKey: chosen, key: requestKey, store: store, online: online) {
                case .success:
                    MBHaptics.play(.sealThud)
                    message = nil
                case .failure(let error):
                    if error != .timedOut && error != .offline && error != .busy { requestKey = RequestKey.make() }
                    message = error.errorDescription
                }
                await LandmarkShelf.shared.load(key, store: store, online: online)
                working = false
            }
        }
    }
}
