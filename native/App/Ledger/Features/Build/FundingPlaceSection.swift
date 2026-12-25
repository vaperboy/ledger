import SwiftUI
import GameCore
import Property
import Simulation

struct FundingPlaceSection: View {
    var countryCode: String
    var cityID: String
    var placeID: String
    var emptyPlot: Bool
    var mine: Bool
    @State private var round: CityFunding?
    @State private var plaque: CityPlaque?
    @State private var owner: CityFunderBadge?
    @State private var card: CityCompanyCard?
    @State private var failure: String?
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let failure { MBEmptyState.error(title: failure, retry: { Task { await load() } }) }
            if let round, round.status != .funded {
                NavigationLink { FundProjectScreen(ref: round.ref) } label: {
                    MBRow(title: "Fund this project", subtitle: "\(round.label), \(store.compact(Double(max(round.raised, round.stateShare)))) of \(store.compact(Double(round.target)))", chevron: true,
                          leading: { MBIconView(.building, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("place-fund")
            }
            if let plaque {
                NavigationLink { FundingPlaqueScreen(placeID: placeID) } label: {
                    MBRow(title: "The plaque", subtitle: "\(plaque.label), \(plaque.total) funders", chevron: true,
                          leading: { MBIconView(.document, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("place-plaque")
            }
            if round == nil && emptyPlot {
                NavigationLink { FundingStartScreen(countryCode: countryCode, cityID: cityID, placeID: placeID) } label: {
                    MBRow(title: "Collect money to build here", subtitle: "Borrow from friends or anyone to pay for the building", chevron: true,
                          leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("place-fund-start")
            }
            if !mine, let card {
                OtherCompanyCard(countryCode: countryCode, cityID: cityID, placeID: placeID, card: card, badge: owner)
            } else if !mine, let owner {
                FunderCompanyBlock(badge: owner)
            }
        }
        .task(id: placeID) { await load() }
    }

    private func load() async {
        let service: any CityService = CityShared.shared.service
        do {
            let all: [CityFunding] = try await service.fundingList(country: countryCode, city: cityID)
            round = all.first { (f: CityFunding) -> Bool in f.placeID == placeID && f.status != .cancelled && f.status != .expired }
            plaque = try await service.fundingPlaque(place: placeID)
            owner = try await service.fundingOwner(place: placeID)
            card = try await mine ? nil : service.companyCard(place: placeID)
            failure = nil
        } catch {
            failure = FundingWords.refusal(error)
        }
    }
}

struct OtherCompanyCard: View {
    var countryCode: String
    var cityID: String
    var placeID: String
    var card: CityCompanyCard
    var badge: CityFunderBadge?
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            CityPlacePicture(read: store.cityMapSummary(CityKey(countryCode: countryCode, cityID: cityID))?.read?.place(placeID), height: 140)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MB.well))
                .accessibilityHidden(true)
            LogoTile(logoID: "", tradeID: card.trade, hue: "", mark: "", size: 64)
                .padding(.top, -MB.Space.xl - MB.Space.m)
                .padding(.leading, MB.Space.m)
            VStack(alignment: .leading, spacing: 0) {
                Text(card.name).mbText(.screenTitle, color: MB.ink).lineLimit(2).accessibilityAddTraits(.isHeader)
                Text([store.engine?.cityServiceTradeName(card.trade), card.address, card.city].compactMap { $0 }.joined(separator: ", "))
                    .mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            if let badge { FunderCompanyBlock(badge: badge) }
            AuthorSafetyButton(author: .player(card.ownerID, card.owner ?? "this player", about: card.name))
            HStack(alignment: .top, spacing: MB.Space.m) {
                if let rating = card.rating, let count = card.ratings, count > 0 {
                    CityServiceFigure(value: "\(rating.formatted(.number.precision(.fractionLength(1)))) of 5", label: count == 1 ? "1 review" : "\(count) reviews")
                }
                CityServiceFigure(value: "\(card.staff)", label: card.staff == 1 ? "person works here" : "people work here")
                CityServiceFigure(value: age, label: "open")
            }
            HStack(spacing: MB.Space.s) {
                NavigationLink { PlayerProfileView(playerID: card.ownerID, knownName: card.owner ?? card.name) } label: { Text("Visit").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("company-card-visit")
                if let mine = store.engine?.state.companies.first(where: { $0.status == .open && $0.countryCode == countryCode }) {
                    Button("Send offer") {
                        CityServicesModel.shared.wanted = card.ownerID + "/" + card.company
                        store.push(.cityServices(.offer(mine.id)))
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("company-card-offer")
                }
            }
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("company-card")
    }

    private var age: String {
        let weeks: Int = max(0, card.openDays)
        if weeks >= 52 { return weeks / 52 == 1 ? "1 year" : "\(weeks / 52) years" }
        return weeks == 1 ? "1 week" : "\(weeks) weeks"
    }
}

struct FundingStartScreen: View {
    var countryCode: String
    var cityID: String
    var placeID: String
    private let asked: Bool
    @Environment(GameStore.self) private var store
    @State private var wantedKind: BuildingKind?
    @State private var wantedFloors: Int
    @State private var friendsOnly = false
    @State private var sending = false
    @State private var started: String?
    @State private var answer: (key: String, state: FundingQuoteState)?
    @State private var attempt = 0
    @State private var explained = false

    init(countryCode: String, cityID: String, placeID: String, wantedKind: BuildingKind? = nil, wantedFloors: Int = 2) {
        self.countryCode = countryCode
        self.cityID = cityID
        self.placeID = placeID
        asked = wantedKind != nil
        _wantedKind = State(initialValue: wantedKind)
        _wantedFloors = State(initialValue: wantedFloors)
    }

    private var key: CityKey { CityKey(countryCode: countryCode, cityID: cityID) }

    private var place: CityPlace? { store.cityMapSummary(key)?.read?.place(placeID)?.place }

    private var plan: FundingPlan { FundingPlan(place: place, country: countryCode, city: cityID) }

    private var detail: String {
        [place?.address, FundingWords.city(cityID)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        VStack(spacing: 0) {
            BuildHeader(title: "Collect money", subtitle: detail)
            MBScroll {
                if let started {
                    BuildNote(text: "Your project is collecting. Invite people. The work starts when the money is in.")
                    NavigationLink { FundProjectScreen(ref: started) } label: { FundingFace(label: "Open the project") }
                        .buttonStyle(MBScalePressStyle(scale: 0.97))
                        .accessibilityIdentifier("funding-open")
                } else {
                    form
                }
            }
        }
        .buildPage()
        .accessibilityIdentifier("funding-start-page")
    }

    @ViewBuilder private var form: some View {
        let plan: FundingPlan = self.plan
        if let chosen = plan.kind(wanted: wantedKind) {
            if !asked { kindList(plan, chosen: chosen) }
            project(plan, kind: chosen, floors: plan.floors(wanted: wantedFloors, kind: chosen))
        } else {
            Text("What will you build?").mbFace(22, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
            kindList(plan, chosen: nil)
        }
    }

    private func kindList(_ plan: FundingPlan, chosen: BuildingKind?) -> some View {
        VStack(spacing: 0) {
            ForEach(plan.choices) { (choice: FundingChoice) in
                let open: Bool = choice.refusal == nil
                let selected: Bool = choice.kind == chosen
                Button {
                    MBHaptics.play(.select)
                    wantedKind = choice.kind
                } label: {
                    HStack(spacing: MB.Space.m) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(plan.title(choice.kind, floors: plan.floors(wanted: wantedFloors, kind: choice.kind))).mbFace(15, 700, MB.ink)
                            if let why = choice.refusal { BuildNote(text: why) }
                        }
                        Spacer(minLength: MB.Space.s)
                        if selected { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                    .opacity(open ? 1 : 0.55)
                }
                .buttonStyle(MBPressStyle())
                .disabled(!open)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("funding-kind-\(choice.kind.rawValue)")
            }
        }
    }

    @ViewBuilder private func project(_ plan: FundingPlan, kind: BuildingKind, floors: Int) -> some View {
        let range: ClosedRange<Int> = plan.floorRange(kind)
        let wanted: String = "\(kind.rawValue).\(floors).\(attempt)"
        let state: FundingQuoteState = answer?.key == wanted ? (answer?.state ?? .asking) : .asking
        if let art = art(kind, floors: floors) {
            BuildingPicture(art: art, height: 170)
                .accessibilityIdentifier("funding-picture")
        }
        Text("Ask others to lend you the money for your \(plan.title(kind, floors: floors).lowercased()).")
            .mbFace(22, 800, MB.ink, .title)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            switch state {
            case .quoted(let quote):
                Text(store.amount(Double(quote.loan))).mbFace(40, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
                BuildNote(text: "The city\u{2019}s price is \(store.amount(Double(quote.cost))).")
            case .asking:
                BuildNote(text: "Asking the city for its price.")
            case .refused(let why):
                BuildNote(text: why, color: MB.ink)
                Button("Ask again") { attempt += 1 }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("funding-quote-retry")
            }
            RealTimeLabel("You have \(RealTimeWords.days(FundingPlan.collectDays)) to collect it", color: MB.inkSoft)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("funding-quote")
        .task(id: wanted) { await price(kind: kind, floors: floors, asked: wanted) }
        if !asked && range.upperBound > range.lowerBound {
            DesignCountRow(title: "Floors",
                           value: Binding(get: { Double(floors) }, set: { (v: Double) in wantedFloors = Int(v.rounded()) }),
                           range: Double(range.lowerBound)...Double(range.upperBound))
        }
        Text("Who can lend?").mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
        HStack(spacing: MB.Space.s) {
            audience("Friends only", icon: .people, chosen: friendsOnly, id: "funding-friends") { friendsOnly = true }
            audience("Everyone", icon: .globe, chosen: !friendsOnly, id: "funding-everyone") { friendsOnly = false }
        }
        Button("Start collecting") { start(kind: kind, floors: floors) }
            .buttonStyle(BuildButtonStyle())
            .disabled(sending || !state.canStart)
            .accessibilityIdentifier("funding-start")
        Button {
            MBHaptics.play(.tick)
            explained.toggle()
        } label: {
            HStack {
                Text("How lenders get it back").mbFace(16, 800, MB.ink)
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft).rotationEffect(.degrees(explained ? 90 : 0))
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("funding-explain")
        if explained {
            BuildNote(text: "Lenders are paid back first when you sell, with a share of the profit. No money moves until someone lends. You can cancel before it is full, and everyone is paid back.")
        }
    }

    private func audience(_ title: String, icon: MBIcon, chosen: Bool, id: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBIconView(icon, size: MB.Icon.l, color: MB.brass)
                Text(title).mbFace(16, 800, MB.ink)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(chosen ? MB.brass.opacity(0.12) : Color.clear))
            .overlay(shape.strokeBorder(chosen ? MB.brass : MB.hair, lineWidth: chosen ? 2 : MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func art(_ kind: BuildingKind, floors: Int) -> ArtShape? {
        guard let ref = store.engine?.state.cityRecord(placeID: placeID)?.ref else { return nil }
        return store.buildingPicture(ref, kind: kind, floors: floors)
    }

    private func price(kind: BuildingKind, floors: Int, asked: String) async {
        let state: FundingQuoteState
        do {
            state = .quoted(try await OnlineBackend.shared.ventureQuote(place: placeID, kind: kind.rawValue, floors: floors, builder: false))
        } catch {
            state = .refused(FundingWords.refusal(error))
        }
        guard !Task.isCancelled else { return }
        answer = (key: asked, state: state)
    }

    private func start(kind: BuildingKind, floors: Int) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            let service: any CityService = CityShared.shared.service
            do {
                try await service.fundingStart(place: placeID, kind: kind.rawValue, floors: floors, audience: friendsOnly ? "friends" : "open")
                let all: [CityFunding] = try await service.fundingList(country: countryCode, city: cityID)
                started = all.first { (f: CityFunding) -> Bool in f.placeID == placeID && f.owned }?.ref
                MBHaptics.play(.outcomeGood)
            } catch {
                store.show(FundingWords.refusal(error), tone: "warn")
            }
        }
    }
}
