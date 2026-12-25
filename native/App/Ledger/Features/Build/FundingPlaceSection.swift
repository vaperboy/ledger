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
    @Environment(GameStore.self) private var store
    @State private var wantedKind: BuildingKind?
    @State private var wantedFloors = 2
    @State private var friendsOnly = true
    @State private var sending = false
    @State private var started: String?
<<<<<<< HEAD
    @State private var quoteFailure: String?
    @State private var quote: CityVentureQuote?

    private static let kinds: [(String, String)] = [
        ("house", "House"), ("apartments", "Flats"), ("mansion", "Mansion"), ("shop", "Shopping centre"), ("restaurant", "Restaurant"),
        ("office", "Offices"), ("hotel", "Hotel"), ("casino", "Casino"), ("factory", "Factory"), ("warehouse", "Warehouse"),
        ("farm", "Farm"), ("parking", "Parking"), ("dataCentre", "Data centre")
    ]
=======
    @State private var answer: (key: String, state: FundingQuoteState)?
    @State private var attempt = 0
>>>>>>> origin/claude/w-p-what-to-build

    private var look: PlayerLook { FundingLook.current }

    private var key: CityKey { CityKey(countryCode: countryCode, cityID: cityID) }

    private var place: CityPlace? { store.cityMapSummary(key)?.read?.place(placeID)?.place }

    private var plan: FundingPlan { FundingPlan(place: place, country: countryCode, city: cityID) }

    private var detail: String {
        [place?.address, FundingWords.city(cityID)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        LookPage(title: "What will you build?", detail: detail) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let started {
                    FundingHeading(title: "Your project is collecting", detail: "Invite people. The work starts when the money is in.")
                    NavigationLink { FundProjectScreen(ref: started) } label: { FundingFace(label: "Open the project") }
                        .buttonStyle(MBScalePressStyle(scale: 0.97))
                        .accessibilityIdentifier("funding-open")
                } else {
                    form
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("funding-start-page")
    }

    @ViewBuilder private var form: some View {
        let plan: FundingPlan = self.plan
        let chosen: BuildingKind? = plan.kind(wanted: wantedKind)
        BuildNote(text: "People lend you the cost. They are paid back first when you sell, with a share of the profit. The city prices the work.", color: look.soft)
        kindList(plan, chosen: chosen)
        if let chosen {
            project(plan, kind: chosen, floors: plan.floors(wanted: wantedFloors, kind: chosen))
        } else {
            BuildNote(text: "The town allows no building here.", color: look.soft)
        }
    }

    private func kindList(_ plan: FundingPlan, chosen: BuildingKind?) -> some View {
        VStack(spacing: 0) {
            ForEach(plan.choices) { (choice: FundingChoice) in
                let open: Bool = choice.refusal == nil
                let selected: Bool = choice.kind == chosen
                let name: String = plan.title(choice.kind, floors: plan.floors(wanted: wantedFloors, kind: choice.kind))
                Button {
                    MBHaptics.play(.select)
                    wantedKind = choice.kind
                } label: {
                    FundingRow(title: name, detail: choice.refusal ?? "", compact: !open) {
                        if open {
                            MBIconView(selected ? .check : .building, size: MB.Icon.m, color: selected ? look.accent : look.soft).frame(width: 40)
                        }
                    }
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
        let asked: String = "\(kind.rawValue).\(floors).\(attempt)"
        let state: FundingQuoteState = answer?.key == asked ? (answer?.state ?? .asking) : .asking
        FundingSection(title: floors == 1 ? "1 floor" : "\(floors) floors")
        ForEach(plan.floorNotes(kind), id: \.self) { (note: String) in
            BuildNote(text: note, color: look.soft)
        }
        HStack(spacing: MB.Space.s) {
            FundingButton(label: "Fewer floors", filled: false, id: "funding-floors-less") { wantedFloors = floors - 1 }
                .disabled(floors <= range.lowerBound)
            FundingButton(label: "More floors", filled: false, id: "funding-floors-more") { wantedFloors = floors + 1 }
                .disabled(floors >= range.upperBound)
        }
        FundingSection(title: "Who can lend")
        HStack(spacing: MB.Space.s) {
            FundingButton(label: "Friends only", filled: friendsOnly, id: "funding-friends") { friendsOnly = true }
            FundingButton(label: "Everyone", filled: !friendsOnly, id: "funding-everyone") { friendsOnly = false }
        }
        if let art = art(kind, floors: floors) {
            BuildingPicture(art: art, height: 140)
                .accessibilityIdentifier("funding-picture")
        }
        VStack(spacing: 0) {
            switch state {
            case .quoted(let quote):
                FundingRow(title: "The city\u{2019}s price", detail: "Building work", value: store.amount(Double(quote.cost))) { FundingIcon(icon: .tag) }
                FundingRow(title: "To be raised", detail: "From the people who lend", value: store.amount(Double(quote.loan)), ruled: false) { FundingIcon(icon: .team) }
<<<<<<< HEAD
            } else if let quoteFailure {
                MBEmptyState.error(title: quoteFailure, retry: { Task { await price() } })
            } else {
                BuildNote(text: "Asking the city for its price.")
=======
            case .asking:
                BuildNote(text: "Asking the city for its price.", color: look.soft)
            case .refused(let why):
                BuildNote(text: why, color: look.ink)
                FundingButton(label: "Ask again", filled: false, id: "funding-quote-retry") { attempt += 1 }
>>>>>>> origin/claude/w-p-what-to-build
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("funding-quote")
<<<<<<< HEAD
        .task(id: "\(kind).\(floors)") { await price() }
        FundingButton(label: "Start collecting", id: "funding-start") { start() }
            .disabled(sending)
        BuildNote(text: "No money moves until someone lends. You can cancel before it is full, and everyone is paid back.")
    }

    private func price() async {
        quote = nil
        quoteFailure = nil
        do { quote = try await OnlineBackend.shared.ventureQuote(place: placeID, kind: kind, floors: floors, builder: false) } catch {
            if !Task.isCancelled { quoteFailure = FundingWords.refusal(error) }
        }
    }

    private func start() {
=======
        .task(id: asked) { await price(kind: kind, floors: floors, asked: asked) }
        FundingButton(label: "Start collecting", id: "funding-start") { start(kind: kind, floors: floors) }
            .disabled(sending || !state.canStart)
        BuildNote(text: "No money moves until someone lends. You can cancel before it is full, and everyone is paid back.", color: look.soft)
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
>>>>>>> origin/claude/w-p-what-to-build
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
