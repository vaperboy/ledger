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
    var flag: String = ""
    var chooseCountry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Kind").marketType(13, 700, MB.inkSoft)
            WrapRow(spacing: MB.Space.s) {
                MBChip(title: "All", isSelected: category == nil) { category = nil }
                    .accessibilityIdentifier("mk-chip-All")
                ForEach(MarketCategory.allCases, id: \.self) { (c: MarketCategory) in
                    MBChip(title: c.rawValue, isSelected: category == c) { category = category == c ? nil : c }
                        .accessibilityIdentifier("mk-chip-" + c.rawValue)
                }
            }
            Text("First in the list").marketType(13, 700, MB.inkSoft).padding(.top, MB.Space.s)
            WrapRow(spacing: MB.Space.s) {
                ForEach(MarketSort.allCases, id: \.self) { (s: MarketSort) in
                    MBChip(title: s.rawValue, isSelected: s == sort) { sort = s }
                }
            }
            MBRowStack(inset: 0) {
                MBRow(title: "Posted in the last 3 days") { MBSwitch(isOn: $recentOnly, label: "Posted in the last 3 days") }
                MBRow(title: "Online sellers only") { MBSwitch(isOn: $onlineOnly, label: "Online sellers only") }
                Button(action: chooseCountry) {
                    MBRow(title: "Country", chevron: true) { Text(flag.isEmpty ? countryName : flag + " " + countryName).mbText(.rowFigure) }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("mk-country")
            }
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
    var count: (MarketCategory?, Bool, Bool) -> Int
    var done: () -> Void
    @Environment(GameStore.self) private var store
    @State private var choosingCountry = false

    private var code: String { countryCode ?? store.engine?.marketHomeCountryCode ?? "" }

    private var now: String {
        let total: Int = count(category, recentOnly, onlineOnly)
        if category == nil && !recentOnly && !onlineOnly { return "Now: everything, \(total.whole) \(MarketWords.noun(nil, total))." }
        var text: String = "Now: \(total.whole) \(MarketWords.noun(category, total))"
        if onlineOnly { text += " from online sellers" }
        if recentOnly { text += " posted in the last 3 days" }
        return text + "."
    }

    private var listed: Bool { category != .homes && category != .looks && category != .materials }

    private var show: String {
        guard listed, let category else {
            if !listed { return "Show " + (category?.rawValue.lowercased() ?? "") }
            let total: Int = count(nil, recentOnly, onlineOnly)
            return "Show \(total.whole) \(MarketWords.noun(nil, total))"
        }
        let total: Int = count(category, recentOnly, onlineOnly)
        return "Show \(total.whole) \(MarketWords.noun(category, total))"
    }

    var body: some View {
        MBTaskPage(title: "Filter", subtitle: "") {
            VStack(alignment: .leading, spacing: 0) {
                MarketPageTitle(title: "What do you want to see?", line: listed ? now : "")
                    .padding(.horizontal, MB.Space.page)
                    .padding(.top, MB.Space.s)
                MarketFilterSheet(category: $category, sort: $sort, recentOnly: $recentOnly, onlineOnly: $onlineOnly,
                                  countryName: store.engine?.marketCountryName(code) ?? "", flag: store.engine?.data.countries[code]?.flag ?? "",
                                  chooseCountry: { choosingCountry = true })
            }
            .mbSheetFooter {
                Button(show) { done() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("mk-filter-show")
            }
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
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let home: String = store.engine?.marketHomeCountryCode ?? ""
        let chosen: String = countryCode ?? home
        let choices: [(code: String, name: String)] = store.engine?.marketCountryChoices ?? []
        let others: [(code: String, name: String)] = choices.filter { (c: (code: String, name: String)) -> Bool in c.code != chosen }
        MBTaskPage(title: "Browse a country", subtitle: "") {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MarketPageTitle(title: "You are looking at " + (store.engine?.marketCountryName(chosen) ?? chosen))
                row(chosen, store.engine?.marketCountryName(chosen) ?? chosen, line: chosen == home ? "Your home country" : "", selected: true)
                    .padding(.horizontal, MB.Space.m)
                    .background(RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous).fill(palette.well))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.m), count: type.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 0) {
                    ForEach(others, id: \.code) { (c: (code: String, name: String)) in
                        VStack(spacing: 0) {
                            row(c.code, c.name, line: c.code == home ? "Your home country" : "", selected: false)
                            MBHairline()
                        }
                    }
                }
            }
            .padding(MB.Space.page)
        }
    }

    private func row(_ code: String, _ name: String, line: String, selected: Bool) -> some View {
        Button {
            MBHaptics.play(.select)
            countryCode = code
            done()
        } label: {
            HStack(spacing: MB.Space.s) {
                Text(store.engine?.data.countries[code]?.flag ?? "").mbText(.cardTitle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).marketType(14, 600).lineLimit(2).minimumScaleFactor(0.7)
                    if !line.isEmpty { Text(line).marketType(12, 400, MB.inkSoft) }
                }
                Spacer(minLength: 0)
                if selected { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("mk-country-" + code)
    }
}
