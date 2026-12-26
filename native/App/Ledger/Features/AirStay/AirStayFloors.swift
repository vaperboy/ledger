import SwiftUI
import GameCore
import Countries
import Simulation

struct AirStayFloors: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var offers: [BuildingFloorOffer] = []
    @State private var mine: [BuildingFloorOffer] = []
    @State private var sending = false
    @State private var pending: PendingAction?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let failure { MBEmptyState.error(title: failure, retry: { Task { await load() } }) }
            if !mine.isEmpty {
                Text("Floors you rent").mbText(.cardTitle)
                ForEach(mine) { (f: BuildingFloorOffer) in row(f, rented: true) }
            }
            if !offers.isEmpty {
                Text("Floors from players").mbText(.cardTitle)
                ForEach(offers) { (f: BuildingFloorOffer) in row(f, rented: false) }
            }
        }
        .padding(.horizontal, mine.isEmpty && offers.isEmpty && failure == nil ? 0 : MB.Space.page)
        .accessibilityIdentifier("stay-floors")
        .mbConfirm($pending)
        .task { await load() }
    }

    private func row(_ f: BuildingFloorOffer, rented: Bool) -> some View {
        HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(f.address), \(OwnBuildingWords.floor(f.level))").mbText(.bodyStrong)
                Text("\(store.buildingMoney(Double(f.rent))) a game month, \(f.landlord)\(f.m2.map { ", \($0) m\u{00B2}" } ?? "")").mbText(.caption, color: MB.inkSoft)
                if let owed = f.arrears, owed > 0 { Text("You owe \(store.buildingMoney(Double(owed)))").mbText(.caption, color: MB.loss) }
            }
            Spacer(minLength: MB.Space.s)
            Button(rented ? "Move out" : "Rent") {
                pending = PendingAction(title: rented ? "Move out" : "Rent this floor",
                                        message: rented ? "Your deposit comes back, less what you owe." : "Deposit \(store.buildingMoney(Double(f.deposit))). Rent is paid when your game reaches month end. After 3 missed months you lose the floor and the deposit pays the debt.",
                                        button: rented ? "Move out" : "Pay \(store.buildingMoney(Double(f.deposit + f.rent)))", alwaysAsk: true,
                                        amount: rented ? nil : Double(f.deposit + f.rent), currency: store.engine?.homeCurrency, run: { take(f, rented: rented) })
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .mbFixedUnlessLarge()
            .disabled(sending)
            .accessibilityIdentifier(rented ? "stay-floor-leave-\(f.id)" : "stay-floor-rent-\(f.id)")
        }
        .frame(minHeight: MB.Space.touch)
    }

    private func load() async {
        guard let service = store.buildingService, let state = store.engine?.state, let company = state.companies.first else {
            return
        }
        do {
            mine = try await service.buildingMine()
            offers = try await service.buildingOffers(country: company.countryCode, city: company.cityID)
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }

    private func take(_ f: BuildingFloorOffer, rented: Bool) {
        guard let service = store.buildingService else { return }
        sending = true
        Task {
            defer { sending = false }
            do {
                if rented {
                    try await service.buildingEnd(place: f.placeID, level: f.level, part: f.part)
                } else {
                    try await service.buildingTake(place: f.placeID, level: f.level, part: f.part, rent: f.rent)
                }
                await online?.syncMarketMoney(store: store)
            } catch {
                store.show(OwnBuildingWords.refusal(error), tone: "warn")
            }
            await load()
        }
    }
}
