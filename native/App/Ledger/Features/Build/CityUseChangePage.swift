import SwiftUI
import GameCore
import Countries
import Property
import OnlineLogic
import Simulation

struct CityUseChangeScreen: View {
    var town: CityKey
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss
    @State private var quotes: [CityUseQuote] = []
    @State private var state: LoadState = .loading
    @State private var chosen: BuildingKind?
    @State private var problem: String?
    @State private var failure: String?
    @State private var sending = false
    @State private var pending: PendingAction?

    private enum LoadState { case loading, ready, unavailable }

    private var quote: CityUseQuote? { quotes.first { $0.kind == chosen } ?? quotes.first { $0.refusal == nil } }

    var body: some View {
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let work = store.engine?.cityUseWork(placeID: placeID) {
                    plainHero
                    working(work)
                } else if let hold = store.engine?.cityUseHold(placeID: placeID) {
                    plainHero
                    held(hold)
                } else if state == .ready, !quotes.isEmpty {
                    choices
                } else if state == .loading {
                    plainHero
                    asking
                } else if failure != nil {
                    plainHero
                    PlaceHeadline(title: "The town did not answer.", sentence: "Your building is fine. Check your internet, then ask again.")
                    Button("Try again") { Task { await load() } }
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("city-use-retry")
                } else {
                    plainHero
                    PlaceHeadline(title: "Changing a building is not available yet.", sentence: "Your building stays as it is. You can still let it out or sell it.")
                    backButton
                }
                if let problem { BuildNote(text: problem) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buildPage()
        .mbDayNightLook()
        .mbConfirm($pending)
        .task { await load() }
        .accessibilityIdentifier("city-use-page")
    }

    private var address: String { store.cityMapSummary(town)?.read?.place(placeID)?.place.address ?? "" }

    private var subtitle: String { address.isEmpty ? "" : "\(address), you own it" }

    private var plainHero: some View {
        PlaceHero(title: "Change use", subtitle: subtitle) {
            PlaceArtLayer(key: .city(placeID)) {
                MBIconView(.building, size: MB.Icon.l, color: MB.inkSoft).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var backButton: some View {
        Button(address.isEmpty ? "Back" : "Back to \(address)") { dismiss() }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("city-use-done")
    }

    @ViewBuilder private func working(_ work: CityUseWork) -> some View {
        let days: Int = max(1, CityNeighbourWords.daysLeft(work.readyAt))
        PlaceHeadline(title: "Becoming \(work.kind.title.lowercased()).")
        RealTimeLabel("Ready \(CityNeighbourWords.when(work.readyAt)).")
        HStack(spacing: MB.Space.s) {
            stage(store.engine?.cityUseKind(placeID: placeID), title: nowName, note: "before")
            MBIconView(.chevron, size: MB.Icon.m, color: MB.gain)
            stage(work.kind, title: work.kind.title, note: "in \(RealTimeWords.days(days))")
        }
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.well))
        Text("Nobody can use the building until the work is done.").mbFace(15, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        backButton
    }

    private func stage(_ kind: BuildingKind?, title: String, note: String) -> some View {
        VStack(spacing: MB.Space.xxs) {
            if let kind, let art = art(kind) {
                BuildingPicture(art: art, height: 96)
            } else {
                MBIconView(.building, size: MB.Icon.l, color: MB.inkSoft).frame(height: 96)
            }
            Text(title).mbFace(16, 700, MB.ink).lineLimit(2).minimumScaleFactor(0.7)
            Text(note).mbFace(13, 500, MB.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var nowName: String {
        if let kind = store.engine?.cityUseKind(placeID: placeID) { return kind.title }
        return store.cityMapSummary(town)?.read?.place(placeID).map { CityMapText.kind($0.place.kind) } ?? "Building"
    }

    @ViewBuilder private var asking: some View {
        PlaceHeadline(title: "What can it become?")
        HStack(spacing: MB.Space.s) {
            MBLoadingDots(color: MB.gain)
            Text("Asking the town what it allows.").mbFace(15, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        if let place = store.cityMapSummary(town)?.read?.place(placeID)?.place {
            MBHairline()
            HStack(spacing: MB.Space.m) {
                MBIconView(.building, size: MB.Icon.m, color: MB.gain)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Now: \(nowName.lowercased())").mbFace(16, 700, MB.ink)
                    Text("\(BuildText.floors(place.floors)), empty").mbFace(13, 500, MB.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func held(_ hold: CityUseHold) -> some View {
        let ref: AssetRef? = store.engine?.state.cityRecord(placeID: placeID)?.ref
        switch hold {
        case .business(let id):
            occupied(id, ref: ref)
        case .leased:
            PlaceHeadline(title: "It is rented out.", sentence: "End the lease first. An empty building can become something else.")
            Button("See the lease") { store.openApp(.airStay, request: .airStayLetting(0)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-use-lease")
        case .listed:
            PlaceHeadline(title: "It is on the market.", sentence: "Take it down first. Then it can become something else.")
            Button("Open My listings") { openListings(ref) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-use-listings")
        case .inUse:
            PlaceHeadline(title: "Someone is using it.", sentence: "Empty it first. An empty building can become something else.")
            if let ref {
                Button("Open the building") { store.push(.building(ref.id)) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-use-building")
            }
        case .notOwned:
            PlaceHeadline(title: "This place is not yours.", sentence: "You can change the buildings you own.")
            backButton
        case .contract, .underWay:
            PlaceHeadline(title: store.engine?.cityUseBlock(placeID: placeID) ?? "")
            backButton
        }
    }

    @ViewBuilder private func occupied(_ id: Int, ref: AssetRef?) -> some View {
        let company: Company? = store.engine?.state.company(id)
        let name: String = company?.name ?? "A business"
        let trade: String = company.flatMap { store.engine?.data.catalog[$0.type]?.name.lowercased() } ?? "business"
        let unit: FloorUnitRead? = store.engine?.buildingFloors(placeID: placeID)?.units.first { (u: FloorUnitRead) -> Bool in
            if case .company(let held, _)? = u.holder { return held == id }
            return false
        }
        HStack(spacing: MB.Space.m) {
            if let e = store.engine, let company {
                let look: BusinessLook = BusinessLook.of(e, company)
                LogoTile(logoID: look.logo, tradeID: company.type, hue: look.banner, mark: "", size: 56)
            }
            PlaceHeadline(title: "\(name) is using it.", sentence: "Your \(trade)")
        }
        Text("Move it out first. An empty building can become something else.").mbFace(15, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        Button("Move \(name) out") {
            if let unit {
                store.push(.ownBuilding(placeID, .floor(level: unit.level, part: unit.part)))
            } else if let ref, store.engine?.state.building(ref) != nil {
                store.push(.building(ref.id))
            } else {
                store.push(.businessPlace(id, ref?.id ?? 0))
            }
        }
        .buttonStyle(BuildButtonStyle())
        .accessibilityIdentifier("city-use-move-out")
        if unit != nil {
            Text("Opens its floor. The button there says \u{201C}Move it out\u{201D}.").mbFace(13, 500, MB.inkSoft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        PlaceLinkRow(icon: .atlas, title: "Find it a new place first", detail: "Then the \(trade) can keep selling", identifier: "city-use-find") { store.openAirStay(companyID: id) }
    }

    private func openListings(_ ref: AssetRef?) {
        if let ref, let row = store.publishedListing(ref) {
            store.openApp(.airStay, request: .airStayLetting(row.id))
        } else {
            store.openApp(.marketplace, tab: .buy, request: .marketMode(.mine))
        }
    }

    private func load() async {
        await CityShared.shared.load(town)
        guard let online, online.isSignedIn else { state = .unavailable; return }
        do {
            quotes = try await online.service.cityUseQuotes(placeID: placeID)
            failure = nil
            state = .ready
        } catch {
            failure = OnlineWords.friendly(error)
            state = .unavailable
        }
    }

    private func money(_ value: Double) -> String { store.engine?.homeCurrency.amount(value) ?? "" }

    private func art(_ kind: BuildingKind) -> ArtShape? {
        guard let ref = store.engine?.state.cityRecord(placeID: placeID)?.ref else { return nil }
        return store.buildingPicture(ref, kind: kind, floors: store.cityMapSummary(town)?.read?.place(placeID)?.place.floors ?? 1)
    }

    private func hero(_ kind: BuildingKind) -> some View {
        PlaceHero(title: "Change use", subtitle: subtitle) {
            ZStack(alignment: .bottom) {
                if let art = art(kind) { BuildingPicture(art: art, height: 220) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func readyText(_ days: Int) -> String { "Ready in " + RealTimeWords.days(max(1, days / 7)) }

    @ViewBuilder private var choices: some View {
        let now: BuildingKind? = store.engine?.cityUseKind(placeID: placeID)
        if let quote {
            let kind: BuildingKind = quote.kind
            hero(kind)
            PlaceHeadline(title: "\(now?.title ?? "Building") to \(kind.title.lowercased())")
        } else {
            plainHero
            PlaceHeadline(title: "What can it become?")
        }
        Text("Permit and building work. The building must be empty.").mbFace(14, 500, MB.inkSoft)
        VStack(spacing: 0) {
            ForEach(quotes) { (q: CityUseQuote) in
                row(q)
                MBHairline()
            }
        }
        if let quote {
            HStack(alignment: .top) {
                if let permit = quote.permit {
                    figure(money(Double(permit)), "permit")
                    figure(money(Double(max(0, quote.cost - permit))), "building work")
                }
                figure(RealTimeWords.days(max(1, quote.days / 7)), "waiting")
            }
            Button("Apply and start work") { ask(quote) }
                .buttonStyle(MBPrimaryButtonStyle())
                .disabled(sending)
                .accessibilityIdentifier("city-use-apply")
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(17, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbFace(11, 600, MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func row(_ q: CityUseQuote) -> some View {
        let kind: BuildingKind = q.kind
        let selected: Bool = q.kind == quote?.kind
        return Button {
            MBHaptics.play(.tick)
            chosen = q.kind
        } label: {
            HStack(spacing: MB.Space.s) {
                if let art = art(kind) {
                    BuildingPicture(art: art, height: MB.Space.touch).frame(width: MB.Space.touch)
                } else {
                    MBIconView(kind.icon, size: MB.Icon.l, color: MB.inkSoft).frame(width: MB.Space.touch)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(kind.title).mbFace(14, 800, MB.ink)
                    if q.refusal == nil {
                        RealTimeLabel(readyText(q.days))
                    } else {
                        Text("Not allowed in this area").mbFace(12, 500, MB.inkSoft)
                    }
                }
                Spacer(minLength: MB.Space.s)
                if q.refusal == nil { Text(money(Double(q.cost))).mbFace(14, 800, MB.ink, .figure) }
            }
            .padding(MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(selected ? MB.brassWash : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(q.refusal != nil)
        .opacity(q.refusal == nil ? 1 : 0.5)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("city-use-\(q.kind.rawValue)")
    }

    private func ask(_ q: CityUseQuote) {
        pending = PendingAction(title: "Start work for " + money(Double(q.cost)), message: "The building cannot be used until the work is done.", button: "Start work", alwaysAsk: true) {
            apply(q)
        }
    }

    private func apply(_ q: CityUseQuote) {
        guard let online, store.engine?.cityUseBlock(placeID: placeID) == nil else { return }
        let kind: BuildingKind = q.kind
        sending = true
        Task {
            do {
                let done = try await OnlineBackend.shared.runOnce(key: RequestKey.make(), op: "use_change",
                                                                  args: ["place": .string(placeID), "kind": .string(kind.rawValue), "atMost": .number(Double(q.cost))], device: DeviceIdentity.current)
                await online.bookSettlements(store: store)
                let charged: Double = done.raw["charged"].double
                let ready: Double = done.raw["readyAt"].double
                store.act { (e: inout GameEngine) in _ = e.beginCityUseChange(placeID: placeID, kind: kind, cost: charged, readyAt: ready) }
                problem = nil
                MBHaptics.play(.outcomeGood)
            } catch {
                problem = CityNeighbourWords.refusal(error)
                MBHaptics.play(.refuse)
            }
            sending = false
        }
    }
}
