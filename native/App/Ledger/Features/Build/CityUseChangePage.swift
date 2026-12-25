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
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let work = store.engine?.cityUseWork(placeID: placeID) {
                    hero(work.kind)
                    Text("Becoming \(work.kind.title.lowercased())").mbFace(24, 800, MB.ink, .title)
                    RealTimeLabel("Ready \(CityNeighbourWords.when(work.readyAt)).")
                } else if let block = store.engine?.cityUseBlock(placeID: placeID) {
                    hero(store.engine?.cityUseKind(placeID: placeID) ?? .shop)
                    BuildNote(text: block)
                } else if state == .ready, !quotes.isEmpty {
                    choices
                } else if state == .loading {
                    BuildNote(text: "Asking the town what it allows.")
                } else if let failure {
                    MBEmptyState.error(title: failure, retry: { Task { await load() } })
                } else {
                    MBEmptyState.nothingYet(title: "Changing a building is not available yet.")
                }
                if let problem { BuildNote(text: problem) }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .mbConfirm($pending)
        .mbScreen(title: "Change use", subtitle: store.cityMapSummary(town)?.read?.place(placeID).map { "\($0.place.address), you own it" } ?? "")
        .task { await load() }
        .accessibilityIdentifier("city-use-page")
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

    @ViewBuilder private func hero(_ kind: BuildingKind) -> some View {
        if let art = art(kind) { BuildingPicture(art: art) }
    }

    private func readyText(_ days: Int) -> String { "Ready in " + RealTimeWords.days(max(1, days / 7)) }

    @ViewBuilder private var choices: some View {
        let now: BuildingKind? = store.engine?.cityUseKind(placeID: placeID)
        if let quote {
            let kind: BuildingKind = quote.kind
            hero(kind)
            Text("\(now?.title ?? "Building") to \(kind.title.lowercased())").mbFace(24, 800, MB.ink, .title)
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
