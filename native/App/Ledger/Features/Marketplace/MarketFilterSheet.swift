import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import Simulation

struct MarketFilterSheet: View {
    @Binding var category: MarketCategory?
    @Binding var sort: MarketSort
    @Binding var recentOnly: Bool
    @Binding var onlineOnly: Bool
    var countryName: String
    var chooseCountry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            WrapRow(spacing: MB.Space.s) {
                MBChip(title: "All", isSelected: category == nil) { category = nil }
                    .accessibilityIdentifier("mk-chip-All")
                ForEach(MarketCategory.allCases, id: \.self) { (c: MarketCategory) in
                    MBChip(title: c.rawValue, isSelected: category == c) { category = category == c ? nil : c }
                        .accessibilityIdentifier("mk-chip-" + c.rawValue)
                }
            }
            WrapRow(spacing: MB.Space.s) {
                ForEach(MarketSort.allCases, id: \.self) { (s: MarketSort) in
                    MBChip(title: s.rawValue, isSelected: s == sort) { sort = s }
                }
            }
            MBRow(title: "Posted in the last 3 days") { MBSwitch(isOn: $recentOnly, label: "Posted in the last 3 days") }
            MBRow(title: "Online sellers only") { MBSwitch(isOn: $onlineOnly, label: "Online sellers only") }
            Button(action: chooseCountry) {
                MBRow(title: "Country", subtitle: countryName, chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("mk-country")
        }
        .padding(MB.Space.page)
    }
}

struct MarketFilterPage: View {
    @Binding var category: MarketCategory?
    @Binding var sort: MarketSort
    @Binding var recentOnly: Bool
    @Binding var onlineOnly: Bool
    @Binding var countryCode: String?
    @Environment(GameStore.self) private var store
    @State private var choosingCountry = false

    private var countryName: String {
        store.engine.map { (e: GameEngine) -> String in e.marketCountryName(countryCode ?? e.marketHomeCountryCode) } ?? ""
    }

    var body: some View {
        MBTaskPage(title: "Filter", subtitle: "Marketplace") {
            MarketFilterSheet(category: $category, sort: $sort, recentOnly: $recentOnly, onlineOnly: $onlineOnly,
                              countryName: countryName, chooseCountry: { choosingCountry = true })
        }
        .navigationDestination(isPresented: $choosingCountry) {
            MarketCountryPage(countryCode: $countryCode, done: { choosingCountry = false })
                .environment(store)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
    }
}

struct MarketCountryPage: View {
    @Binding var countryCode: String?
    var done: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let chosen: String = countryCode ?? store.engine?.marketHomeCountryCode ?? ""
        MBTaskPage(title: "Browse a country", subtitle: "Marketplace") {
            VStack(spacing: MB.Space.xs) {
                ForEach(store.engine?.marketCountryChoices ?? [], id: \.code) { (c: (code: String, name: String)) in
                    MBChoiceRow(title: c.name, selected: c.code == chosen) {
                        countryCode = c.code
                        done()
                    }
                    .accessibilityIdentifier("mk-country-" + c.code)
                }
            }
            .padding(MB.Space.page)
        }
    }
}
