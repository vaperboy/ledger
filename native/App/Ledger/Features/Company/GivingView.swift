import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct GivingWords {
    static func standing(_ v: Double) -> String {
        if v <= 0 { return "Unknown" }
        if v < 20 { return "Noticed" }
        if v < 40 { return "Known" }
        if v < 60 { return "Liked" }
        if v < 80 { return "Respected" }
        return "Loved"
    }

    static func headline(city: String, standing v: Double) -> String {
        v > 0 ? "\(city) knows your name" : "\(city) does not know you yet"
    }

    static func icon(_ giftID: String) -> MBIcon {
        switch giftID {
        case "fest": return .sun
        case "food": return .team
        case "schol", "park": return .star
        case "gallery": return .crest
        case "wing": return .home
        default: return .gift
        }
    }

    static func demandLift(_ e: GameEngine, place: Giving.Place) -> Double? {
        let company: Company? = e.state.companies.first { (c: Company) -> Bool in
            c.status == .open && c.cityID == place.cityID && c.countryCode == place.countryCode
        }
        return company.map { (c: Company) -> Double in (Giving.demandFactor(c, e.state) - 1) * 100 }
    }
}

struct GivingView: View {
    @Environment(GameStore.self) var store
    var inGroup: Bool = false
    @State private var pending: PendingAction?
    @State private var placeKey = ""
    @State private var foundationOpen = false
    @State private var sponsorships: SponsorshipsRead?
    @State private var sponsorshipsFailure: String?
    @Environment(OnlineSession.self) private var online: OnlineSession?

    var body: some View {
        let places: [Giving.Place] = store.engine?.givingPlaces ?? []
        let place: Giving.Place? = places.first { (p: Giving.Place) -> Bool in p.key == placeKey } ?? places.first
        Group {
            if inGroup {
                LookPage(title: "Giving back", detail: place?.name ?? "", sky: 150) { page(places, place) }
            } else {
                MBTaskPage(title: "Giving back", subtitle: place?.name ?? "") { page(places, place) }
            }
        }
        .navigationDestination(isPresented: $foundationOpen) { GivingFoundationPage().environment(store) }
        .mbConfirm($pending)
        .task { await loadSponsorships() }
    }

    private func loadSponsorships() async {
        guard let online, online.isSignedIn else { return }
        do {
            sponsorships = try await online.service.sponsorships()
            sponsorshipsFailure = nil
        } catch {
            sponsorshipsFailure = OnlineWords.friendly(error)
        }
    }

    @ViewBuilder private var sponsorshipSection: some View {
        if let sponsorshipsFailure { MBEmptyState.error(title: sponsorshipsFailure, retry: { Task { await loadSponsorships() } }) }
        if let s = sponsorships, !s.given.isEmpty || !s.received.isEmpty {
            MBCardSection("Sponsorships") {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(s.received) { (r: SponsorshipRow) in sponsorshipRow((r.sponsor ?? "A player") + " sponsored " + r.company, r.amount) }
                    ForEach(s.given) { (r: SponsorshipRow) in sponsorshipRow("You sponsored " + r.company, r.amount) }
                }
            }
            .accessibilityIdentifier("giving-sponsorships")
        }
    }

    private func sponsorshipRow(_ title: String, _ amount: Double) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(store.compact(amount)).mbText(.bodyStrong)
        }
        .padding(.vertical, MB.Space.s)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func page(_ places: [Giving.Place], _ place: Giving.Place?) -> some View {
        if let e = store.engine {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if !inGroup { GivingCityHero() }
                if let place {
                    standing(e, place, places)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(e.giftOptions.enumerated()), id: \.element.id) { (p: (offset: Int, element: Giving.Gift)) in
                            if p.offset > 0 { MBHairline() }
                            giftRow(e, p.element, place)
                        }
                    }
                    Text("Gifts come from your own cash, not a company.").mbText(.caption, color: MB.inkFaint)
                } else {
                    Text("You need a city to give to: open a company or choose a home city first.").mbText(.body, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                summary(e, place)
                if e.foundation == nil {
                    Button { MBHaptics.play(.tick); foundationOpen = true } label: { Text("Start a foundation").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("giving-foundation")
                }
                if let f = e.foundation { foundationFigures(e, capital: f.capital, given: f.given) }
                marksSection(e)
                sponsorshipSection
            }
        }
    }

    private func standing(_ e: GameEngine, _ place: Giving.Place, _ places: [Giving.Place]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(GivingWords.headline(city: place.name, standing: place.standing))
                .mbText(.storyTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if places.count > 1 { cityPicker(places, current: place) }
            VStack(spacing: MB.Space.s) {
                HStack {
                    Text("Standing in the city").mbText(.body)
                    Spacer(minLength: MB.Space.s)
                    Text(GivingWords.standing(place.standing)).mbText(.bodyStrong)
                }
                MBProgressBar(fraction: place.standing / 100, height: 8)
            }
            .accessibilityElement(children: .combine)
            MBInfoLine("It fades slowly.", title: "Standing",
                       full: "More standing brings a little more demand to your companies in \(place.name). It fades slowly.")
        }
    }

    private func summary(_ e: GameEngine, _ place: Giving.Place?) -> some View {
        let cur: Currency = e.homeCurrency
        let marks = e.givingMarks
        let given: Double = e.givingGiven
        var items: [MBFigureItem] = [
            given > 0 ? MBFigureItem(label: "Given so far", value: cur.compact(given)) : MBFigureItem(label: "Your cash", value: cur.compact(e.state.cash)),
            MBFigureItem(label: "Places with your name", value: "\(marks.count)", note: "\(marks.filter { $0.yearly }.count) renew each year"),
        ]
        if let place, let lift = GivingWords.demandLift(e, place: place) {
            items.append(MBFigureItem(label: "More demand here", value: "+" + Figures.percentPoints(lift, decimals: 1)))
        }
        if let place, e.givingHireEase(place) > 0 {
            items.append(MBFigureItem(label: "Easier to hire", value: "+" + Figures.percentPoints(e.givingHireEase(place) * 100, decimals: 0), note: "new applicants ask less"))
        }
        return MBFigureGrid(items: items, columns: min(3, items.count)).mbCard()
    }

    private func foundationFigures(_ e: GameEngine, capital: Double, given: Double) -> some View {
        let cur: Currency = e.homeCurrency
        return MBCardSection("Foundation") {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                FlatRow(label: "Endowment", value: cur.compact(capital), rule: false)
                FlatRow(label: "Given so far", value: cur.compact(given))
                FlatRow(label: "Next yearly grant", value: cur.compact(capital * (store.engine?.givingGrantShare ?? 0)), sub: "about \(Figures.percentPoints((store.engine?.givingGrantShare ?? 0) * 100, decimals: 0)) of the endowment, spread over the cities you work in")
                Text("The capital stays; only the yearly grant is given. It adds legacy and goodwill every year and cannot be withdrawn.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func cityPicker(_ places: [Giving.Place], current: Giving.Place) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MB.Space.xs) {
                ForEach(places, id: \.key) { (p: Giving.Place) in
                    MBChip(title: p.name, isSelected: p.key == current.key) { placeKey = p.key }
                }
            }
        }
    }

    private static func liftWord(_ v: Double) -> String { v < 5 ? "a little" : v < 10 ? "some" : v < 20 ? "a good deal" : "a great deal" }

    private static func legacyWord(_ v: Double) -> String { v < 20 ? "A short" : v < 100 ? "A lasting" : "A lasting, great" }

    private func giftRow(_ e: GameEngine, _ g: Giving.Gift, _ place: Giving.Place) -> some View {
        let cur: Currency = e.homeCurrency
        let cost: Double = e.giftCost(g.id)
        let done: Bool = e.giftDone(g.id, place: place)
        let short: Bool = e.state.cash < cost
        return Button {
            MBHaptics.play(.tick)
            pending = PendingAction(
                title: "\(g.name) in \(place.name)?",
                message: "Costs \(cur.amount(cost)) from your own cash" + (g.yearly ? ", and again every year; if you cannot pay one year the sponsorship ends." : ", once.")
                    + " Your standing in \(place.name) rises \(Self.liftWord(g.standing)) and it adds \(Self.legacyWord(g.legacy).lowercased()) legacy. It cannot be undone, and there is no financial return except the small demand lift in that city.",
                button: g.yearly ? "Sponsor" : "Give", destructive: true) { give(g, place) }
        } label: {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBIconView(GivingWords.icon(g.id), size: MB.Icon.m, color: MB.brass).frame(width: 24)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(g.name).mbText(.name)
                    Text(g.detail).mbText(.caption, color: MB.inkSoft)
                    if done {
                        Text("Done in \(place.name).").mbText(.caption, color: MB.gain)
                    } else if short {
                        Text("Short by \(cur.compact(cost - e.state.cash)).").mbText(.caption, color: MB.inkFaint)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(cur.compact(cost) + (g.yearly ? " / yr" : "")).mbText(.rowFigure, color: short && !done ? MB.loss : MB.ink)
            }
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(done || short)
        .accessibilityIdentifier("gift-\(g.id)")
    }

    private func give(_ g: Giving.Gift, _ place: Giving.Place) {
        guard let r = store.act({ $0.give(giftID: g.id, countryCode: place.countryCode, cityID: place.cityID) }) else { return }
        switch r {
        case .ok: store.show("\(store.engine?.givingMarks.first?.name ?? g.name). Standing in \(place.name) rose.", tone: "good")
        case .notEnoughCash: MBHaptics.play(.refuse); store.show("Not enough cash for that gift.", tone: "warn")
        case .alreadyDone: store.show("Already done there.", tone: "warn")
        case .unknown: store.show("That gift is not available.", tone: "warn")
        }
    }

    @ViewBuilder private func marksSection(_ e: GameEngine) -> some View {
        let marks = e.givingMarks
        MBCardSection("Your marks") {
            if marks.isEmpty {
                Text("Nothing yet. Each gift leaves a named mark here and in your legacy.").mbText(.caption, color: MB.inkFaint)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(marks.enumerated()), id: \.offset) { n, m in
                        if n > 0 { MBHairline() }
                        HStack(alignment: .firstTextBaseline) {
                            Text(m.name).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Text((m.yearly ? "Yearly · " : "") + GameCalendar.dateString(week: m.week)).mbText(.caption, color: MB.inkFaint)
                        }.padding(.vertical, MB.Space.s)
                    }
                }
            }
        }
    }
}

struct GivingFoundationPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @State private var pending: PendingAction?
    @State private var endowment = 0

    var body: some View {
        MBTaskPage(title: "Start a foundation") {
            if let e = store.engine {
                if e.foundation == nil {
                    form(e)
                } else {
                    Text("Your foundation is running.").mbText(.body, color: MB.inkSoft)
                }
            }
        }
        .mbConfirm($pending)
    }

    static func steps(_ e: GameEngine) -> [Double] {
        [1.0, 5, 20, 50].map { (m: Double) -> Double in (e.homeCurrency.scaledPrice(m * 1e6) / 1000).rounded() * 1000 }
    }

    private func form(_ e: GameEngine) -> some View {
        let cur: Currency = e.homeCurrency
        let steps: [Double] = Self.steps(e)
        let amount: Double = steps[min(endowment, steps.count - 1)]
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBInfoLine("Give once; about 4% of it goes out every year, for good.", title: "Endowment",
                       full: "Put money in once and it gives about 4% of the endowment every year, for good. Your name goes on it, and your legacy and image grow. The money is gone from your cash for good.", tint: MB.inkSoft)
            MBSegmented(selection: $endowment, items: Array(steps.indices), title: { cur.compact(steps[$0]) }, label: "Endowment")
            Text("Yearly grant: about \(cur.compact(amount * (store.engine?.givingGrantShare ?? 0))).").mbText(.caption, color: MB.inkFaint)
            if e.state.cash < amount { Text("Short by \(cur.compact(amount - e.state.cash)).").mbText(.caption, color: MB.inkFaint) }
        }
        .mbSheetFooter {
            Button { start(cur, amount) } label: { Text("Start the foundation").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(e.state.cash < amount)
                .accessibilityIdentifier("giving-foundation-start")
        }
    }

    private func start(_ cur: Currency, _ amount: Double) {
        pending = PendingAction(
            title: "Endow a foundation with \(cur.compact(amount))?",
            message: "\(cur.amount(amount)) leaves your cash for good. It then gives about \(cur.amount(amount * (store.engine?.givingGrantShare ?? 0))) a year to schools, clubs and people in need in the cities you work in. It adds legacy and improves your public image. You cannot take the money back or add to it later.",
            button: "Start the foundation", destructive: true) {
            switch store.act({ $0.startFoundation(amount: amount) }) {
            case .ok?:
                store.show("The foundation is started with \(cur.compact(amount)).", tone: "good")
                dismiss()
            case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough cash for that endowment.", tone: "warn")
            case .alreadyDone?: store.show("You already have a foundation.", tone: "warn")
            default: store.show("It could not be started.", tone: "warn")
            }
        }
    }
}

private struct GivingCityHero: View {
    var body: some View {
        if let reward = SeasonRewards.item("screen.citynight") {
            GeometryReader { (g: GeometryProxy) in
                BackdropPicture(reward: reward, tall: true, moving: false)
                    .frame(width: g.size.width, height: g.size.height)
            }
            .frame(height: 260)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.65), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -MB.Space.page)
            .accessibilityHidden(true)
        }
    }
}
