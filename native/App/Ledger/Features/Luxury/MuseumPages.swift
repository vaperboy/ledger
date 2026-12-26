import SwiftUI
import GameCore
import Simulation
import OnlineLogic

struct MuseumEntryRow: View {
    var body: some View {
        NavigationLink {
            MuseumPage()
        } label: {
            MBRow(title: "Your museum", subtitle: "Show your pieces in your own gallery", chevron: true, leading: { MBIconView(.trophy, size: MB.Icon.l, color: MB.ink) }, trailing: { EmptyView() })
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("museum-open")
    }
}

struct MuseumPicture: View {
    var source: ArtSource?
    var size: CGSize

    var body: some View {
        ArtImage(source: source, size: size, contentMode: .fit, shape: .rounded(0)) { MBIconView(.diamond, size: MB.Icon.l, color: LateGameTones.plinth) }
            .accessibilityHidden(true)
    }
}

struct MuseumItem: Identifiable {
    var id: String
    var title: String
    var source: ArtSource?
    var framed: Bool
}

struct MuseumScene: View {
    var things: [MuseumItem]
    var emptySpot = false
    var cars: [CarStyle] = []
    var carNames: [String] = []

    private static let pointsPerMetre: Double = 14

    private func car(_ style: CarStyle) -> some View {
        let width: Double = (HomeArt.carMetresWide(style, angle: .sw) ?? 0) * Self.pointsPerMetre
        let height: Double = width / (HomeArt.aspect(HomeArt.carKey(style, angle: .sw)) ?? 1.5)
        return ArtImage(source: HomePictures.car(style), size: CGSize(width: width, height: height), contentMode: .fit, shape: .rounded(0)) { Color.clear }
    }

    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: MB.Space.m) {
                ForEach(things) { (t: MuseumItem) in
                    VStack(spacing: MB.Space.xxs) {
                        MuseumPicture(source: t.source, size: CGSize(width: 120, height: 92))
                            .padding(MB.Space.xs)
                            .overlay { if t.framed { Rectangle().stroke(LateGameTones.gold, lineWidth: 4) } }
                        if !t.framed {
                            Rectangle().fill(LateGameTones.plinth).frame(width: 56, height: 18)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(t.title)
                }
                if emptySpot {
                    VStack(spacing: MB.Space.xxs) {
                        MBIconView(.plus, size: MB.Icon.l, color: LateGameTones.gold)
                        Text("Empty spot").mbText(.caption, color: LateGameTones.gold)
                    }
                    .frame(minWidth: 130, minHeight: 100)
                    .overlay { RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(LateGameTones.gold, style: StrokeStyle(lineWidth: 2, dash: [6, 4])) }
                    .accessibilityHidden(true)
                }
            }
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity, minHeight: 200)
            .background(LateGameTones.wall)
            if cars.isEmpty {
                Rectangle().fill(LateGameTones.floor).frame(height: 28)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: min(cars.count, 2)), spacing: MB.Space.xs) {
                    ForEach(Array(cars.enumerated()), id: \.offset) { (_: Int, style: CarStyle) in car(style) }
                }
                .padding(MB.Space.s)
                .frame(maxWidth: .infinity)
                .background(LateGameTones.floor)
                .accessibilityElement()
                .accessibilityLabel(carNames.joined(separator: ", "))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
    }
}

enum MuseumArt {
    static func thing(kind: String, artItemID: String) -> ArtSource? {
        kind == "wine" ? HomePictures.art("wine." + artItemID) : ArtLibrary.luxurySource(itemID: artItemID)
    }
}

private enum MuseumRoomTab: String, CaseIterable {
    case gallery, garage, trophies

    var title: String {
        switch self {
        case .gallery: return "Gallery"
        case .garage: return "Garage"
        case .trophies: return "Trophy cabinet"
        }
    }
}

struct MuseumPage: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var tab: MuseumRoomTab = .gallery
    @State private var visitors: MuseumVisitors?
    @State private var message: String?
    @State private var arranging = false
    @State private var showingVisitors = false
    @State private var browsing = false
    @State private var loans: MuseumLoansRead?
    @State private var lending: MuseumLendable?
    @State private var failure: String?

    var body: some View {
        let read: MuseumRead? = store.engine?.museum()
        MBTaskPage(title: "Your museum", subtitle: read?.homeTitle ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let read, read.homeKey != nil {
                    content(read)
                } else {
                    choose
                }
                if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                if let failure { MBEmptyState.error(title: failure, retry: { Task { await loadVisits() } }) }
                Button("Other museums") { browsing = true }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(minHeight: MB.Space.touch)
                    .accessibilityIdentifier("museum-browse")
            }
        }
        .mbPageLook(MBAppLook.museum)
        .task { await loadVisits() }
        .navigationDestination(item: $lending) { (thing: MuseumLendable) in LendPiecePage(piece: thing) }
        .navigationDestination(isPresented: $arranging) { MuseumArrangePage() }
        .navigationDestination(isPresented: $showingVisitors) { MuseumVisitorsPage(visitors: visitors) }
        .navigationDestination(isPresented: $browsing) { MuseumBrowsePage() }
    }

    private func loadVisits() async {
        store.act { (e: inout GameEngine) in e.bringBackLoans(today: EventDays.text(.now)) }
        guard online.isSignedIn else { return }
        do {
            visitors = try await online.service.museumVisitors()
            loans = try await online.service.museumLoans()
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }

    @ViewBuilder private var choose: some View {
        let homes: [Home] = (store.engine?.homes() ?? []).filter { $0.rooms.contains(.gallery) && !$0.isLet }
        if homes.isEmpty {
            MBEmptyState.nothingYet(title: "A museum needs a home with a gallery room")
        } else {
            Text("Choose the home that becomes your museum.").mbText(.body)
            ForEach(homes) { (h: Home) in
                MBChoiceRow(title: h.title, subtitle: h.cityName, selected: false) { publish(h.id) }
                    .accessibilityIdentifier("museum-home-\(h.id)")
            }
        }
    }

    private func rooms(_ read: MuseumRead) -> [MuseumRoomTab] {
        let cabinet: Bool = LaterFeatures.offers(.trophiesAndCollections) || read.trophies.contains { (t: MuseumTrophy) -> Bool in t.shown }
        return cabinet ? MuseumRoomTab.allCases : [.gallery, .garage]
    }

    private func content(_ read: MuseumRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $tab, items: rooms(read), title: { (t: MuseumRoomTab) -> String in t.title }, style: .tabs, label: "Room")
            MuseumLoansBlock(received: loans?.received ?? [], lent: store.engine?.lentThings ?? [], given: loans?.given ?? [])
            VStack(alignment: .leading, spacing: MB.Space.m) {
                let parked: [HomeCar] = store.engine?.parkedCars(in: read.homeKey ?? "") ?? []
                switch tab {
                case .gallery:
                    if read.pieces.isEmpty && parked.isEmpty && (loans?.received ?? []).isEmpty {
                        MBEmptyState.nothingYet(title: "Nothing on the wall yet")
                    } else {
                        MuseumScene(things: read.pieces.map { (t: HomeThing) -> MuseumItem in
                            MuseumItem(id: t.id, title: t.title, source: HomePictures.thing(t), framed: t.kind == .art)
                        } + (loans?.received ?? []).map { (l: MuseumLoan) -> MuseumItem in
                            MuseumItem(id: l.id, title: l.title, source: MuseumArt.thing(kind: l.kind, artItemID: l.artItemID), framed: l.kind == "art")
                        }, cars: parked.map(\.style), carNames: parked.map(\.title))
                    }
                    ForEach(loans?.received ?? []) { (l: MuseumLoan) in
                        HStack(spacing: MB.Space.s) {
                            Text(l.title + (l.name.map { ", lent by " + $0 } ?? "")).mbText(.caption, color: MB.inkSoft)
                            Spacer(minLength: 0)
                            AuthorSafetyButton(author: ContentAuthor(kind: .loan, ref: l.id, name: l.name ?? "this player"), compact: true)
                        }
                    }
                case .garage:
                    if read.cars.isEmpty {
                        MBEmptyState.nothingYet(title: "No cars parked at this home")
                    } else {
                        MuseumScene(things: [], cars: parked.map(\.style), carNames: parked.map(\.title))
                        ForEach(parked) { (car: HomeCar) in
                            Button { lending = store.engine?.museumLendable(car.id) } label: {
                                MBRow(title: car.title, subtitle: "In the garage", chevron: store.engine?.museumLendable(car.id) != nil)
                            }
                            .buttonStyle(MBPressStyle())
                            .accessibilityIdentifier("museum-car-\(car.id)")
                            MBHairline()
                        }
                    }
                case .trophies:
                    if read.trophies.isEmpty { MBEmptyState.nothingYet(title: "No trophies yet") }
                    ForEach(read.trophies) { (t: MuseumTrophy) in
                        MBChoiceRow(title: t.name, subtitle: t.shown ? "On show" : "In the cabinet", selected: t.shown) { toggle(t) }
                            .accessibilityIdentifier("museum-trophy-\(t.id)")
                    }
                }
            }
            .mbSectionSlide(tab, in: rooms(read), spacing: MB.Space.m)
            MBFigureGrid(items: [
                MBFigureItem(label: "visitors this month", value: visitors.map { "\($0.count)" } ?? "-"),
                MBFigureItem(label: "pieces shown", value: "\(read.shownCount)"),
                MBFigureItem(label: read.theme.map { "for a \($0.word) theme" } ?? "for a theme", value: "\(read.theme?.count ?? 0) of \(read.theme?.needed ?? 3)")
            ])
            if let tickets = store.engine?.museumTicketsLastWeek, tickets > 0 {
                BuildLine(label: "Tickets last week", value: store.compact(tickets), ruled: false)
            }
            if !read.isOpen {
                Text("The museum opens to visitors at 3 pieces.").mbText(.caption, color: MB.inkSoft)
            }
            HStack(spacing: MB.Space.s) {
                Button("Arrange the room") { arranging = true }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("museum-arrange")
                Button("Who came") { showingVisitors = true }
                    .buttonStyle(MBSecondaryButtonStyle())
                    .accessibilityIdentifier("museum-visitors")
            }
            Button("Close the museum") { close() }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("museum-close")
        }
    }

    private func toggle(_ t: MuseumTrophy) {
        guard let key = store.engine?.museumHome else { return }
        store.act { (e: inout GameEngine) in _ = e.setMuseumTrophy(t.id, shown: !t.shown) }
        publish(key)
    }

    private func publish(_ key: String) {
        Task {
            do {
                try await MuseumActions.open(key, store: store, online: online)
                message = nil
            } catch {
                message = (error as? OnlineError)?.errorDescription
            }
        }
    }

    private func close() {
        Task {
            do {
                try await MuseumActions.close(store: store, online: online)
                message = nil
            } catch {
                message = (error as? OnlineError)?.errorDescription
            }
        }
    }
}

struct MuseumArrangePage: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var picked: String?
    @State private var message: String?
    @State private var lending: MuseumLendable?

    var body: some View {
        let key: String = store.engine?.museumHome ?? ""
        let things: [HomeThing] = store.engine?.homeThings() ?? []
        let shown: [HomeThing] = things.filter { $0.homeID == key }
        let chosen: HomeThing? = things.first { $0.id == picked }
        MBTaskPage(title: "Place a piece", subtitle: "Gallery wall") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MuseumScene(things: shown.map { (t: HomeThing) -> MuseumItem in MuseumItem(id: t.id, title: t.title, source: HomePictures.thing(t), framed: t.kind == .art) }, emptySpot: true)
                HStack {
                    Text("Your things").mbText(.name)
                    Spacer()
                    Text("Tap one").mbText(.caption, color: MB.inkSoft)
                }
                if things.isEmpty { MBEmptyState.nothingYet(title: "Buy art, watches or wine first") }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: MB.Space.s) {
                    ForEach(things) { (t: HomeThing) in tile(t, museum: key) }
                }
                if let chosen {
                    let onShow: Bool = chosen.homeID == key
                    Button(onShow ? "Take down the \(chosen.title)" : "Place the \(chosen.title)") { apply(chosen, museum: key) }
                        .buttonStyle(MBPrimaryButtonStyle())
                        .accessibilityIdentifier("museum-place")
                    if let lendable = store.engine?.museumLendable(chosen.id), lendable.lentUntil == nil {
                        Button("Lend it to a friend") { lending = lendable }
                            .buttonStyle(MBSecondaryButtonStyle())
                            .accessibilityIdentifier("museum-lend")
                    }
                }
                if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                Text("A piece on show cannot be sold until you take it down.").mbText(.caption, color: MB.inkSoft)
            }
        }
        .navigationDestination(item: $lending) { (thing: MuseumLendable) in LendPiecePage(piece: thing) }
        .mbPageLook(MBAppLook.museum)
    }

    private func tile(_ t: HomeThing, museum key: String) -> some View {
        Button {
            MBHaptics.play(.select)
            picked = t.id
            message = nil
        } label: {
            VStack(spacing: MB.Space.xxs) {
                MuseumPicture(source: HomePictures.thing(t), size: CGSize(width: 72, height: 56))
                Text(t.title).mbText(.caption).lineLimit(2).multilineTextAlignment(.center)
                Text(t.homeID == key ? "On show" : t.homeID == nil ? "Vault" : "Another home").mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: 130)
            .mbCard()
            .overlay { if picked == t.id { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).stroke(LateGameTones.gold, lineWidth: 2) } }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked == t.id ? .isSelected : [])
        .accessibilityIdentifier("museum-thing-\(t.id)")
    }

    private func apply(_ t: HomeThing, museum key: String) {
        var refusal: String?
        store.act { (e: inout GameEngine) in
            if t.homeID == key {
                if case .failure(let why) = e.removeHomeThing(t.id) { refusal = why.message }
                return
            }
            let rooms: [HomeRoomID] = (e.home(key)?.rooms ?? []).sorted { (a: HomeRoomID, b: HomeRoomID) -> Bool in a == .gallery && b != .gallery }
            refusal = "There is no room for this piece."
            for room in rooms {
                if case .success = e.placeHomeThing(t.id, home: key, room: room) {
                    refusal = nil
                    break
                }
            }
        }
        message = refusal
        picked = nil
        Task {
            do {
                try await MuseumActions.open(key, store: store, online: online)
            } catch {
                message = (error as? OnlineError)?.errorDescription
            }
        }
    }
}

struct MuseumVisitorsPage: View {
    var visitors: MuseumVisitors?

    var body: some View {
        MBTaskPage(title: "Who came", subtitle: "Last 30 days") {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if let visitors, !visitors.people.isEmpty {
                    ForEach(Array(visitors.people.enumerated()), id: \.offset) { (_: Int, p: MuseumVisitors.Person) in
                        MBRow(title: p.name ?? "A player", subtitle: EventWords.date(p.day))
                        MBHairline()
                    }
                } else {
                    MBEmptyState.nothingYet(title: visitors == nil ? "Visitors are not available right now" : "No visitors yet")
                }
            }
        }
        .mbPageLook(MBAppLook.museum)
    }
}

struct MuseumBrowsePage: View {
    @Environment(OnlineSession.self) private var online
    @State private var found: [MuseumListing]?
    @State private var problem: String?
    @State private var chosen: MuseumListing?

    var body: some View {
        MBTaskPage(title: "Museums") {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if let problem {
                    MBEmptyState.error(title: problem, retry: { Task { await load() } })
                } else if let found {
                    if found.isEmpty { MBEmptyState.nothingYet(title: "No museums are open yet") }
                    ForEach(found) { (m: MuseumListing) in
                        Button {
                            MBHaptics.play(.tick)
                            chosen = m
                        } label: {
                            MBRow(title: m.mine ? "Your museum" : (m.name ?? "A player") + "'s museum", subtitle: "\(m.visit.title), \(m.visit.cityName). \(m.visits) visits", chevron: true,
                                  leading: { MBIconView(.trophy, size: MB.Icon.l, color: MB.ink) }, trailing: { EmptyView() })
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(MBPressStyle())
                        MBHairline()
                    }
                } else {
                    MBSkeletonCard(kind: .half)
                }
            }
        }
        .mbPageLook(MBAppLook.museum)
        .task { await load() }
        .navigationDestination(item: $chosen) { (m: MuseumListing) in MuseumVisitPage(owner: m.owner) }
    }

    private func load() async {
        do {
            found = try await online.service.museums(country: nil)
            problem = nil
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }
}

extension MuseumListing: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct MuseumVisitPage: View {
    var owner: String
    @Environment(OnlineSession.self) private var online
    @State private var listing: MuseumListing?
    @State private var home: FriendHome?
    @State private var faces: [String: PlayerProfile] = [:]
    @State private var line: String = MuseumVisitPage.lines[0]
    @State private var problem: String?

    private static let lines: [String] = ["Lovely room", "Great cars", "I will be back"]

    var body: some View {
        MBTaskPage(title: listing.map { $0.mine ? "Your museum" : ($0.name ?? "A player") + "'s museum" } ?? "Museum", subtitle: listing?.visit.title ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let listing {
                    scene(listing)
                    if !listing.mine, let home { book(listing, home: home) }
                } else if let problem {
                    MBEmptyState.error(title: problem, retry: { Task { await load() } })
                } else {
                    MBSkeletonCard(kind: .hero)
                }
                if listing != nil, let problem { Text(problem).mbText(.caption, color: MB.loss) }
            }
        }
        .mbPageLook(MBAppLook.museum)
        .task { await load() }
    }

    @ViewBuilder private func scene(_ m: MuseumListing) -> some View {
        MuseumScene(things: m.visit.things.enumerated().map { (i: Int, t: HomeVisit.Thing) -> MuseumItem in
            MuseumItem(id: "\(i)", title: t.title, source: MuseumArt.thing(kind: t.kind, artItemID: t.artItemID), framed: t.kind == "art")
        } + (m.loans ?? []).map { (l: MuseumLoan) -> MuseumItem in
            MuseumItem(id: l.id, title: l.title, source: MuseumArt.thing(kind: l.kind, artItemID: l.artItemID), framed: l.kind == "art")
        }, cars: m.visit.cars.map { CarStyle(rawValue: $0.style) ?? .saloon }, carNames: m.visit.cars.map(\.title))
        heart(m)
        ForEach(Array(m.visit.cars.enumerated()), id: \.offset) { (_: Int, car: HomeVisit.Car) in
            MuseumLoanCard(title: car.title, line: car.onDrive ? "On the drive" : "In the garage")
        }
        ForEach(Array(m.visit.things.enumerated()), id: \.offset) { (_: Int, t: HomeVisit.Thing) in
            MuseumLoanCard(title: t.title, line: Self.about(t, owner: m.mine ? "You" : m.name ?? "They"))
        }
        ForEach(m.loans ?? []) { (l: MuseumLoan) in
            MuseumLoanCard(title: l.title, line: "On loan from \(l.name ?? "a player") until \(MuseumLoanWords.day(l.until))")
            AuthorSafetyButton(author: ContentAuthor(kind: .loan, ref: l.id, name: l.name ?? "this player"))
        }
    }

    @ViewBuilder private func heart(_ m: MuseumListing) -> some View {
        if !m.mine {
            let liked: Bool = m.liked ?? false
            Button("\u{2665} \(m.likes ?? (liked ? 1 : 0))") {
                attempt { try await online.service.likeMuseum(owner: owner) }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .frame(minHeight: MB.Space.touch)
            .disabled(liked)
            .accessibilityLabel((liked ? "Liked, " : "Like the museum, ") + "\(m.likes ?? (liked ? 1 : 0))")
            .accessibilityIdentifier("museum-like")
        } else if let likes = m.likes, likes > 0 {
            Text("\u{2665} \(likes)").mbText(.caption, color: MB.inkSoft)
                .accessibilityLabel("\(likes) \(likes == 1 ? "like" : "likes")")
        }
    }

    private static func about(_ t: HomeVisit.Thing, owner: String) -> String {
        let what: String = t.note ?? t.kind.capitalized
        guard let year = t.year else { return what }
        return what + " \(owner) bought it in \(year)."
    }

    private func book(_ m: MuseumListing, home: FriendHome) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Guest book").mbText(.name)
                Spacer()
                Text("\(home.notes.count) signed").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(home.notes) { (n: HomeGuestNote) in
                MBRow(title: n.author ?? "A player", subtitle: n.body, leading: {
                    PlayerFace(identity: faces[n.authorID].map { (p: PlayerProfile) -> PlayerIdentity in PlayerIdentity(profile: p) }
                        ?? PlayerIdentity(id: n.authorID, name: n.author ?? "A player", isYou: n.mine), size: MB.Space.touch)
                }, trailing: { EmptyView() })
                MBHairline()
            }
            WrapRow(spacing: MB.Space.s) {
                ForEach(Self.lines, id: \.self) { (text: String) in
                    BuildChip(title: text, selected: line == text, identifier: "museum-line-\(text)") { line = text }
                }
            }
            Button("Sign the guest book") {
                let text: String = line
                attempt { try await online.service.writeHomeNote(requestID: UUID().uuidString, ownerID: owner, key: m.key, body: text) }
            }
            .buttonStyle(MBPrimaryButtonStyle())
            .accessibilityIdentifier("museum-sign")
        }
    }

    private func attempt(_ work: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await work()
                problem = nil
                await load()
            } catch {
                problem = (error as? OnlineError)?.errorDescription
            }
        }
    }

    private func load() async {
        do {
            let found: MuseumListing = try await online.service.visitMuseum(owner: owner)
            listing = found
            home = (try? await online.service.friendHomes(ownerID: owner))?.first { $0.key == found.key }
            for author in Set((home?.notes ?? []).prefix(10).map(\.authorID)) where faces[author] == nil {
                faces[author] = try? await online.service.profile(id: author)
            }
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }
}
