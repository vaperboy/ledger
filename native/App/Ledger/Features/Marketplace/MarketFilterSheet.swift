import SwiftUI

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
