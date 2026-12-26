import SwiftUI
import Countries
import Businesses
import Simulation

enum TradeListWords {
    static func headline(total: Int, fits: Int, sector: String, loading: Bool, city: String, nothing: Bool) -> String {
        if nothing { return "No trade matches" }
        if loading { return "Working out prices for \(city)" }
        if sector != "All" { return "\(fits) of these \(total) fit your money" }
        return "\(fits) \(fits == 1 ? "trade fits" : "trades fit") your money"
    }

    static func line(query: String, sector: String, loading: Bool, cash: String, city: String, nothing: Bool) -> String {
        if nothing {
            let asked: String = query.trimmingCharacters(in: .whitespaces)
            return asked.isEmpty ? "Try fewer choices, or clear everything." : "Nothing is called \u{201C}\(asked)\u{201D}. Try another word, or clear everything."
        }
        if loading { return "You can search and look around already." }
        if sector != "All" { return "The others say how much is missing." }
        return "You have \(cash). Prices are for \(city)."
    }

    static func loading(_ trades: [TradeChoice]) -> Bool {
        trades.contains { $0.choosable } && !trades.contains { $0.payback != nil }
    }

    static func demand(_ level: CityMarket.DemandLevel) -> String {
        switch level {
        case .high: return "Many want it"
        case .medium: return "Some want it"
        case .low: return "Few want it"
        }
    }

    static func shown(_ trades: [TradeChoice], query: String, sector: String, fitsCash: Bool, fastPayback: Bool, handsOff: Bool, skill: Bool) -> [TradeChoice] {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        let known: [Int] = trades.filter { $0.choosable }.compactMap { $0.paybackHigh }.sorted()
        let cut: Int = known.isEmpty ? 0 : known[(known.count - 1) / 3]
        return trades.filter { (t: TradeChoice) -> Bool in
            if !q.isEmpty && !(t.name.lowercased().contains(q) || t.sector.lowercased().contains(q)) { return false }
            if sector != "All" && t.sector != sector { return false }
            if fitsCash && !t.choosable { return false }
            if handsOff && !t.handsOff { return false }
            if skill && !t.needsSkill { return false }
            if fastPayback { guard let h = t.paybackHigh, h <= cut else { return false } }
            return true
        }
    }
}

extension StartCompanyScreen {
    private var activeFilters: [(String, () -> Void)] {
        var out: [(String, () -> Void)] = []
        if fitsCash { out.append(("Enough money", { fitsCash = false })) }
        if fastPayback { out.append(("Quick money back", { fastPayback = false })) }
        if handsOffOnly { out.append(("Runs without me", { handsOffOnly = false })) }
        if skillOnly { out.append(("I do the work", { skillOnly = false })) }
        return out
    }

    private func matching(_ s: StartTradeSummary) -> [TradeChoice] {
        TradeListWords.shown(s.trades, query: query, sector: sector, fitsCash: fitsCash, fastPayback: fastPayback, handsOff: handsOffOnly, skill: skillOnly)
    }

    func clearFilters() {
        query = ""
        fitsCash = false
        fastPayback = false
        handsOffOnly = false
        skillOnly = false
        sector = "All"
    }

    private var tradeColumns: [GridItem] { [GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top), GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top)] }

    var tradeStep: some View {
        MBScroll {
            if choosingStarts {
                LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                    ForEach(0..<StartChoices.count, id: \.self) { _ in MBSkeletonCard(kind: .half) }
                }
            } else if onlyFour, let s = summary {
                FirstTradePage(city: s.cityName, choices: firstChoices, needs: needs, quotes: s.quotes, currency: s.currency, startMoney: s.cash, picked: $firstPick,
                               open: { (t: TradeChoice) in select(t) }, seeAll: { showAllTrades = true })
            } else if let s = summary {
                everyTrade(s)
            } else {
                CityPageHeading(title: "Working out prices", text: "This takes a moment.")
                LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                    ForEach(0..<6, id: \.self) { _ in MBSkeletonCard(kind: .half) }
                }
            }
        }
    }

    @ViewBuilder private func everyTrade(_ s: StartTradeSummary) -> some View {
        let list: [TradeChoice] = matching(s)
        let loading: Bool = TradeListWords.loading(s.trades)
        CityPageHeading(title: TradeListWords.headline(total: list.count, fits: list.filter(\.choosable).count, sector: sector, loading: loading, city: s.cityName, nothing: list.isEmpty),
                        text: TradeListWords.line(query: query, sector: sector, loading: loading, cash: s.currency.amount(s.cash), city: s.cityName, nothing: list.isEmpty))
        HStack(spacing: MB.Space.s) {
            MBField(text: $query, placeholder: "Search trades")
                .accessibilityIdentifier("start-search")
            Button {
                MBHaptics.play(.tick)
                showFilter = true
            } label: {
                HStack(spacing: MB.Space.xs) {
                    MBIconView(.filter, size: MB.Icon.s, color: MB.brass)
                    Text(activeFilters.isEmpty ? "Filter" : "Filter \(activeFilters.count)").mbText(.buttonS, color: MB.ink).lineLimit(1)
                }
                .padding(.horizontal, MB.Space.m)
                .frame(minHeight: MB.Space.touch)
                .background(Capsule().fill(MBInk(MB.well)))
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("start-filter")
        }
        if !activeFilters.isEmpty {
            WrapRow(spacing: MB.Space.s) {
                ForEach(activeFilters, id: \.0) { (chip: (String, () -> Void)) in
                    MBChip(title: chip.0 + "  \u{00D7}", isSelected: true) { chip.1() }
                        .accessibilityLabel("Remove " + chip.0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        MBSegmented(selection: $sector, items: ["All"] + s.sectors, title: { $0 }, style: .tabs, label: "Sector")
        if list.isEmpty {
            Button("Clear filters") { clearFilters() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("start-clear")
        }
        if !s.suggested.isEmpty && (list.isEmpty || (!filtering)) {
            heading("Suggested for your cash", trailing: "")
            LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                ForEach(s.suggested.prefix(2).compactMap { id in s.trades.first { $0.id == id } }) { (t: TradeChoice) in
                    SuggestedTradeCard(choice: t, currency: s.currency) { select(t) }
                        .coachAnchor(.tradeList, enabled: t.id == s.trades.first(where: { $0.choosable })?.id)
                }
            }
        }
        if !list.isEmpty {
            heading("Every trade", trailing: "\(s.trades.count) in all")
            VStack(spacing: 0) {
                ForEach(list) { (t: TradeChoice) in
                    TradeRow(choice: t, currency: s.currency) { select(t) }
                    MBHairline()
                }
            }
        }
        Text(list.isEmpty ? "Clear everything to see all \(s.trades.count) trades again." : "Nothing is guaranteed: a new business can lose money at first.")
            .mbText(.caption, color: MB.inkFaint)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var filtering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || fitsCash || fastPayback || handsOffOnly || skillOnly || sector != "All"
    }

    private func heading(_ title: String, trailing: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbText(.cardTitle, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            Text(trailing).mbText(.caption, color: MB.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder var filterSheet: some View {
        if let s = summary {
            let count: Int = matching(s).count
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CityPageHeading(title: "\(count) \(count == 1 ? "trade fits" : "trades fit") your choices", text: "Switch on what matters to you.")
                toggle("I have enough money for it", "You have \(s.currency.amount(s.cash))", $fitsCash)
                toggle("Earns its money back quickly", "Only the quickest third of all trades", $fastPayback)
                toggle("Runs without me", "Your staff can do the daily work", $handsOffOnly)
                toggle("I do the work myself", "You learn the job and work in it", $skillOnly)
                Text("Kind of business").mbText(.name)
                WrapRow(spacing: MB.Space.s) {
                    ForEach(["All"] + s.sectors, id: \.self) { (name: String) in
                        let n: Int = name == "All" ? s.trades.count : s.trades.filter { $0.sector == name }.count
                        MBChip(title: "\(name) \(n)", isSelected: sector == name) { sector = name }
                    }
                }
                HStack(spacing: MB.Space.s) {
                    Button("Clear filters") { clearFilters() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    Button("Show \(count) \(count == 1 ? "trade" : "trades")") { showFilter = false }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("start-filter-show")
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.l)
        }
    }

    private func toggle(_ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        MBRow(title: title, subtitle: detail) { MBSwitch(isOn: on, label: title) }
    }
}
