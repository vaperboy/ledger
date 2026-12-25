import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CitySealedScreen: View {
    var town: CityKey
    var placeID: String?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var rows: [StateLandRow] = []
    @State private var chosen: String?
    @State private var state: LoadState = .loading
    @State private var amount: Double = 0
    @State private var sent: [String: Double] = [:]
    @State private var problem: String?
    @State private var pending: PendingAction?
    @State private var requestID = UUID().uuidString

    @State private var failure: String?

    private enum LoadState { case loading, ready, unavailable }

    private var rare: [CityRarePlace] { CityNeighbours.shared.rare[town] ?? [] }
    private var current: CityRarePlace? { rare.first { $0.placeID == (chosen ?? placeID) } ?? rare.first }
    private func row(_ id: String) -> StateLandRow? { rows.first { $0.placeID == id } }

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let current {
                    tabs(current)
                    detail(current)
                } else if state == .loading {
                    BuildNote(text: "Looking for rare places.")
                } else if let failure {
                    MBEmptyState.error(title: failure, retry: { Task { await load() } })
                } else if state == .unavailable {
                    MBEmptyState.nothingYet(title: "Sealed bids are not available yet.")
                } else {
                    MBEmptyState.nothingYet(title: "There are no rare places in this town.")
                }
                if let problem { BuildNote(text: problem) }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .mbConfirm($pending)
        .mbScreen(title: "Sealed bids", subtitle: current.map { $0.address } ?? "")
        .task { await load() }
        .accessibilityIdentifier("city-sealed-page")
    }

    private func load() async {
        guard let online, online.isSignedIn else { state = .unavailable; return }
        await CityShared.shared.load(town)
        await CityNeighbours.shared.load(town, service: online.service)
        do {
            rows = try await online.service.stateLand(country: town.countryCode)
            failure = nil
            state = .ready
        } catch {
            failure = OnlineWords.friendly(error)
            state = .unavailable
        }
    }

    private func money(_ value: Double) -> String { store.engine?.homeCurrency.amount(value) ?? "" }

    private func tabs(_ current: CityRarePlace) -> some View {
        let read: CityMapRead? = store.cityMapSummary(town)?.read
        return HStack(alignment: .top, spacing: MB.Space.s) {
            ForEach(rare) { (place: CityRarePlace) in
                Button {
                    MBHaptics.play(.tick)
                    chosen = place.placeID
                    amount = 0
                    requestID = UUID().uuidString
                } label: {
                    VStack(spacing: MB.Space.xxs) {
                        CityPlacePicture(read: read?.place(place.placeID), height: 48)
                        Text(place.short).mbFace(12, 800, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(status(place)).mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(MB.Space.s)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(place.placeID == current.placeID ? MB.brass : MB.hairStrong, lineWidth: place.placeID == current.placeID ? 2 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityAddTraits(place.placeID == current.placeID ? .isSelected : [])
                .accessibilityIdentifier("city-rare-\(place.kind.rawValue)")
            }
        }
    }

    private func status(_ place: CityRarePlace) -> String {
        if place.taken { return "sold" }
        guard let left = row(place.placeID)?.secondsLeft, left > 0 else { return "open" }
        return "closes " + CityNeighbourWords.when(Date().timeIntervalSince1970 + left).components(separatedBy: " at ")[0]
    }

    @ViewBuilder private func detail(_ place: CityRarePlace) -> some View {
        Text(place.title).mbFace(24, 800, MB.ink, .title)
        Text("Highest bid wins. Nobody sees your bid. One bid each, and you cannot change it.").mbFace(14, 500, MB.inkSoft)
        if place.taken {
            BuildNote(text: "This place has been sold.")
        } else if let land = row(place.placeID) {
            bid(land)
        } else if state == .ready {
            BuildNote(text: "You need a place in this town before you can bid.")
        }
    }

    @ViewBuilder private func bid(_ land: StateLandRow) -> some View {
        let value: Double = min(land.maximum, max(land.minimum, amount.rounded()))
        if let mine = sent[land.placeID] ?? land.myBid {
            Text("Your sealed bid").mbFace(13, 600, MB.inkSoft)
            Text(money(mine)).mbFace(34, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
        } else if land.maximum > land.minimum {
            Text("Your bid").mbFace(13, 600, MB.inkSoft)
            Text(money(value)).mbFace(34, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
            MBSlider(value: Binding(get: { value }, set: { (v: Double) in amount = v.rounded() }), range: land.minimum...land.maximum,
                     step: max(1, ((land.maximum - land.minimum) / 100).rounded()), marks: [], label: "Your bid")
            HStack {
                Text("\(money(land.minimum)), lowest").mbFace(11, 600, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text("\(money(land.maximum)), highest").mbFace(11, 600, MB.inkSoft)
            }
        }
        VStack(spacing: 0) {
            if let left = land.secondsLeft, left > 0 {
                CityNeighbourFacts(icon: .hourglass, title: "Closes \(CityNeighbourWords.when(Date().timeIntervalSince1970 + left))", detail: "24 hours after the first bid. Bidding late gives no edge")
            } else {
                CityNeighbourFacts(icon: .hourglass, title: "Closes 24 hours after the first bid", detail: "Bidding late gives no edge")
            }
            MBHairline()
            CityNeighbourFacts(icon: .lock, title: "Your money is held", detail: "Back the same moment if you do not win")
        }
        if (sent[land.placeID] ?? land.myBid) == nil {
            Button("Place sealed bid") { ask(land, value) }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("city-sealed-bid")
        }
    }

    private func ask(_ land: StateLandRow, _ value: Double) {
        pending = PendingAction(title: "Bid " + money(value), message: "You get one hidden bid. The money is held. The highest bid wins, everybody else gets it back.", button: "Bid", alwaysAsk: true) {
            Task {
                guard let online else { return }
                do {
                    try await online.service.sealedBid(land.placeID, amount: value, requestID: requestID)
                    sent[land.placeID] = value
                    problem = nil
                    MBHaptics.play(.outcomeGood)
                } catch {
                    problem = CityNeighbourWords.refusal(error)
                    MBHaptics.play(.refuse)
                }
                await online.bookSettlements(store: store)
            }
        }
    }
}
