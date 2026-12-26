import SwiftUI
import GameCore
import Property
import Simulation

struct FundingListScreen: View {
    @Environment(GameStore.self) private var store
    @State private var city: [CityFunding]?
    @State private var friends: [CityFunding] = []
    @State private var failure: String?

    var body: some View {
        let key: CityKey = store.cityKey("")
        LookPage(title: "Projects to fund", detail: FundingWords.city(key.cityID)) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let failure {
                    MBEmptyState.error(title: failure, retry: { Task { await load(key) } })
                } else if let city {
                    let public_: [CityFunding] = city.filter { !$0.owned }
                    group("In your city", public_, empty: "Nothing is collecting in your city right now.")
                    group("From you and your friends", friends.filter { (f: CityFunding) -> Bool in !public_.contains { (p: CityFunding) -> Bool in p.ref == f.ref } },
                          empty: "No friend is collecting. Invitations show up here.")
                } else {
                    MBSkeletonCard(kind: .half)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("funding-list-page")
        .task { await load(key) }
    }

    private func group(_ title: String, _ list: [CityFunding], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FundingSection(title: title)
            if list.isEmpty { BuildNote(text: empty) }
            ForEach(list, id: \.ref) { (f: CityFunding) in
                NavigationLink { FundProjectScreen(ref: f.ref) } label: {
                    FundingRow(title: f.label, detail: f.address ?? FundingWords.city(f.cityID),
                               value: store.compact(Double(max(f.raised, f.stateShare))), under: "of \(store.compact(Double(f.target)))") {
                        FundingPicture(kind: f.kind, height: 44).frame(width: 56)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("funding-row-\(f.ref)")
            }
        }
    }

    private func load(_ key: CityKey) async {
        let service: any CityService = CityShared.shared.service
        do {
            friends = try await service.fundingFriends()
            city = try await service.fundingList(country: key.countryCode, city: key.cityID)
            failure = nil
        } catch {
            failure = FundingWords.refusal(error)
        }
    }
}
