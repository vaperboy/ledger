import SwiftUI
import GameCore
import Countries
import Simulation

enum HomeRepairsTab: String, CaseIterable, Hashable { case repairs = "Repairs", collections = "Collections" }

struct HomeRepairsPage: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var tab: HomeRepairsTab = .repairs
    @State private var board: HomeFlipBoard?
    @State private var opened: HomesRoute?
    @State private var finding = false
    @State private var browsing = false

    var body: some View {
        let s: HomesYoursSummary? = store.summary("homes.yours", HomesYoursSummary.make)
        let country: String = store.engine?.homeCountry.code ?? ""
        MBTaskPage(title: "Repairs and collections", subtitle: "My home") {
            VStack(spacing: MB.Space.l) {
                if let hero = s.flatMap({ $0.lived ?? $0.homes.first }) {
                    HomeHeroPicture(source: HomePictures.photo(countryCode: hero.countryCode, tier: hero.tier, luxuryItemID: hero.luxuryItemID), ratio: 1.9)
                }
                MBSegmented(selection: $tab, items: HomeRepairsTab.allCases, title: { (t: HomeRepairsTab) -> String in t.rawValue }, style: .range, label: "Repairs or collections",
                            identifier: { (t: HomeRepairsTab) -> String in "homes-tab-" + t.rawValue.lowercased() })
                if tab == .repairs {
                    repairs(country)
                } else if let s {
                    collections(s.plaques)
                }
            }
            .mbSheetFooter(when: tab == .repairs || hasNext(s?.plaques ?? [])) { mainButton(s?.plaques ?? []) }
        }
        .navigationDestination(item: $opened) { (route: HomesRoute) in HomesRouteView(route: route, country: country) { opened = nil }.mbDayNightLook() }
        .navigationDestination(isPresented: $finding) { HomesForSalePage(start: .rundown).mbDayNightLook() }
        .navigationDestination(isPresented: $browsing) { HomesForSalePage().mbDayNightLook() }
        .closesOnRetap(of: .build) {
            opened = nil
            finding = false
            browsing = false
        }
    }

    @ViewBuilder private func repairs(_ country: String) -> some View {
        let running: [HomeFlip] = (board?.mine ?? []).filter { $0.status != "sold" }
        let working: Int = running.filter { $0.status == "working" }.count
        PlaceHeadline(title: working == 1 ? "One home is being fixed." : (working > 1 ? "\(working) homes are being fixed." : "Fix a home and sell it."),
                      sentence: "Buy a run-down home, fix it and sell it for more.")
        HomeFlipList(country: country, part: .mine, open: { (id: String) in opened = .flip(id) }, loaded: { (found: HomeFlipBoard) in board = found })
    }

    @ViewBuilder private func collections(_ all: [HomeCollectionRead]) -> some View {
        let won: Int = all.filter(\.earned).count
        PlaceHeadline(title: HomeCollectionWords.headline(won: won, total: all.count), sentence: closest(all).map(HomeCollectionWords.hint) ?? "")
        VStack(spacing: 0) {
            ForEach(all) { (p: HomeCollectionRead) in
                MBHairline()
                row(p)
            }
        }
    }

    private func row(_ p: HomeCollectionRead) -> some View {
        HStack(spacing: MB.Space.m) {
            picture(p.id)
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(p.id.title).mbFace(16, 700, MB.ink)
                GeometryReader { (geo: GeometryProxy) in
                    ZStack(alignment: .leading) {
                        Capsule().fill(MB.well)
                        Capsule().fill(p.earned ? MB.brass : MB.gain)
                            .frame(width: geo.size.width * (p.earned ? 1 : CGFloat(p.have) / CGFloat(max(p.target, 1))))
                    }
                }
                .frame(height: 5)
            }
            Text(p.earned ? "Plaque" : "\(p.have) of \(p.target)").mbFace(15, 800, p.earned ? MB.brass : MB.ink)
        }
        .padding(.vertical, MB.Space.s)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func picture(_ id: HomeCollectionID) -> some View {
        let source: ArtSource? = art(id)
        if let source {
            ArtImage(source: source, size: CGSize(width: 58, height: 58), contentMode: id == .cellar || id == .garage ? .fit : .fill, shape: .rounded(0)) { MB.well }
        } else {
            MBIconView(.home, size: MB.Icon.l, color: MB.inkSoft).frame(width: 58, height: 58).background(MB.well)
        }
    }

    private func art(_ id: HomeCollectionID) -> ArtSource? {
        switch id {
        case .cellar: return thing(.wine)
        case .gallery: return thing(.art)
        case .watches: return thing(.watches)
        case .garage: return HomePictures.car(.classic)
        case .abroad: return HomePictures.photo(countryCode: "ES", tier: 2)
        }
    }

    private func thing(_ kind: HomeItemKind) -> ArtSource? {
        store.engine?.homeThings().first { $0.kind == kind }.flatMap { HomePictures.thing($0) }
    }

    private func hasNext(_ all: [HomeCollectionRead]) -> Bool {
        guard let next = closest(all) else { return false }
        return next.id != .cellar || cellarHome != nil
    }

    private var cellarHome: Home? { store.engine?.homes().first { $0.rooms.contains(.cellar) && !$0.isLet } }

    private func closest(_ all: [HomeCollectionRead]) -> HomeCollectionRead? {
        all.filter { !$0.earned && $0.have < $0.target }.max { Double($0.have) / Double(max($0.target, 1)) < Double($1.have) / Double(max($1.target, 1)) }
    }

    @ViewBuilder private func mainButton(_ all: [HomeCollectionRead]) -> some View {
        if tab == .repairs {
            Button("Find a run-down home") { finding = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("homes-find-rundown")
        } else if let next = closest(all) {
            switch next.id {
            case .cellar:
                if let cellar = cellarHome {
                    collectionButton("Buy wine") { store.openListedHome(cellar.id) }
                }
            case .gallery: collectionButton("Buy art") { store.openApp(.luxury) }
            case .watches: collectionButton("Buy a watch") { store.openApp(.luxury) }
            case .garage: collectionButton("Buy a car") { store.openApp(.luxury) }
            case .abroad: collectionButton("Browse homes") { browsing = true }
            }
        }
    }

    private func collectionButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("homes-collection-buy")
    }
}

enum HomeCollectionWords {
    static func number(_ n: Int) -> String {
        let words: [String] = ["no", "one", "two", "three", "four", "five", "six"]
        return words.indices.contains(n) ? words[n] : String(n)
    }

    static func capital(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    static func headline(won: Int, total: Int) -> String {
        if won == 0 { return "No plaques yet, \(number(total)) to win." }
        if won >= total { return "Every plaque is won." }
        return capital(number(won)) + (won == 1 ? " plaque" : " plaques") + " won, " + number(total - won) + " to go."
    }

    static func hint(_ p: HomeCollectionRead) -> String {
        let left: Int = max(p.target - p.have, 0)
        let more: String = capital(number(left)) + " more "
        switch p.id {
        case .cellar: return more + (left == 1 ? "wine" : "wines") + " and the cellar gets its plaque."
        case .gallery: return more + (left == 1 ? "artwork" : "artworks") + " and the gallery gets its plaque."
        case .watches: return more + (left == 1 ? "watch" : "watches") + " and the watch case gets its plaque."
        case .garage: return more + (left == 1 ? "car" : "cars") + " and the garage gets its plaque."
        case .abroad: return "A home in " + number(left) + " more " + (left == 1 ? "country" : "countries") + " gets you a plaque."
        }
    }
}
