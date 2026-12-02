import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum ChainWords {
    static func ownerText(_ e: GameEngine, companyID: Int, showFull: Bool = false) -> String {
        let o: OwnerLine = e.ownerLine(companyID: companyID)
        if o.youPercent >= 99.5 && !showFull { return "Owned by you" }
        return "Owned by you " + StructureWords.percent(o.youPercent)
    }

    static func lowered(_ s: String) -> String { s.prefix(1).lowercased() + s.dropFirst() }

    static func runnerName(_ gm: GroupManagement?, companyID: Int) -> String {
        guard let line = gm?.lines.first(where: { (l: GroupManagement.Line) -> Bool in l.id == companyID }) else { return "you" }
        return line.runner?.name ?? line.above.first?.name ?? "you"
    }

    static func place(_ s: Chains.StoreLine, brand: String) -> String {
        let prefix: String = brand + " "
        if s.name.hasPrefix(prefix) && s.name.count > prefix.count { return String(s.name.dropFirst(prefix.count)) }
        return s.cityName.isEmpty ? s.name : s.cityName
    }
}

enum ChainHealthState {
    static func of(_ health: StructureNode.Health) -> MBStatusPill.State {
        switch health {
        case .thriving, .healthy: return .ok
        case .tight, .setup: return .tight
        case .struggling: return .bad
        }
    }
}

struct ChainHeadOffice: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: Chains.Summary

    private var locations: LocationsSummary? { store.summary("locations.\(summary.id)") { e in LocationsSummary.make(e, chainID: summary.id) } }

    var body: some View {
        if let h = engine.chainHeadOffice(chainID: summary.id), let head = summary.stores.first {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    MBCrestWell(art: EmpireArt.trade(summary.tradeID), size: .s44, label: h.title)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Head office · \(head.cityName.isEmpty ? head.name : head.cityName)").mbText(.cardTitle, color: MB.ink).lineLimit(1)
                        Text(ChainWords.ownerText(engine, companyID: head.id)).mbText(.caption, color: MB.inkSoft)
                            .accessibilityIdentifier("chain-owner-line")
                    }
                    Spacer(minLength: 0)
                    if let health = locations?.chainHealth { MBStatusPill(text: health.title, state: ChainHealthState.of(health)) }
                }
                HStack(alignment: .top, spacing: MB.Space.l) {
                    post("CEO", h.ceoName, headID: head.id)
                    post("Chain manager", h.chainManagerName, headID: head.id)
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(h.services) { sv in
                        MBRow(title: sv.title, subtitle: sv.detail) {
                            MBIconView(sv.active ? .check : .minus, size: 18, color: sv.active ? MB.gain : MB.inkFaint)
                        }
                    }
                }
            }
            .padding(MB.Space.l)
            .mbCard()
        }
    }

    @ViewBuilder private func post(_ title: String, _ name: String?, headID: Int) -> some View {
        if let name {
            VStack(spacing: MB.Space.xs) {
                MBPortrait(face: nil, name: name, mood: nil, size: .s, label: name, ring: .none)
                Text(title).mbText(.micro, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
        } else {
            Button { store.push(.hire(headID)) } label: {
                VStack(spacing: MB.Space.xs) {
                    Circle()
                        .strokeBorder(MB.brass, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(width: 36, height: 36)
                        .overlay { MBIconView(.plus, size: 14, color: MB.brass) }
                    Text("Hire").mbText(.micro, color: MB.brass)
                    Text(title).mbText(.micro, color: MB.inkSoft)
                }
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Hire a \(title.lowercased())")
        }
    }
}

struct ChainLocationCard: View {
    @Environment(GameStore.self) var store
    var line: Chains.StoreLine
    var place: String
    var tradeID: String
    var isHead: Bool
    var health: StructureNode.Health?
    var action: StructureNode.Action
    var runnerName: String?
    var runnerRole: String?
    var runnerFace: String?
    var currency: Currency
    var canLeave: Bool
    var rulesOpen: Bool
    var onRules: () -> Void
    var onSell: () -> Void
    var onClose: () -> Void

    @State private var actionsOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBCrestWell(art: EmpireArt.trade(tradeID), size: .s44, label: place)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    HStack(spacing: MB.Space.s) {
                        Text(place).mbText(.name, color: MB.ink).lineLimit(1)
                        if isHead { MBStatusPill(text: "Head office", state: .live) }
                    }
                    Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
                Spacer(minLength: MB.Space.s)
                if let health { MBStatusPill(text: health.title, state: ChainHealthState.of(health)) }
            }
            HStack(alignment: .center, spacing: MB.Space.s) {
                runner
                Spacer(minLength: MB.Space.s)
                if line.status == .setup {
                    MBRingGauge(value: 0.25, label: "Setting up", tone: .caution, size: .s28, style: .segments(4))
                    MBStatusPill(text: "Opening soon", state: .tight)
                } else {
                    MBMoney(amount: line.profit, currency: currency, role: .rowFigure, kind: .change)
                }
            }
            HStack(spacing: MB.Space.s) {
                actionLink
                Spacer(minLength: MB.Space.s)
                MBRoundButton(icon: .settings, label: "Store actions") { actionsOpen = true }
                    .accessibilityIdentifier("chain-branch-\(line.id)")
            }
        }
        .mbSheet(isPresented: $actionsOpen, title: line.name, detent: .fit) {
            VStack(alignment: .leading, spacing: 0) {
                Button { actionsOpen = false; onRules() } label: {
                    MBRow(title: rulesOpen ? "Hide own rules" : "Own rules", chevron: true) { MBIconView(.settings, size: 18, color: MB.brass) }
                }
                .buttonStyle(MBRowButtonStyle())
                if canLeave {
                    Button { actionsOpen = false; onSell() } label: {
                        MBRow(title: "Sell the branch", chevron: true) { MBIconView(.coinIn, size: 18, color: MB.brass) }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    Button { actionsOpen = false; onClose() } label: {
                        MBRow(title: "Close the branch", chevron: true) { MBIconView(.close, size: 18, color: MB.loss) }
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        }
    }

    private var detail: String {
        let status: String = line.status == .setup ? "setting up" : line.staff.peopleText
        let rules: String = line.ownRules > 0 ? " · own rules" : ""
        return line.cityName.isEmpty ? status + rules : line.cityName + " · " + status + rules
    }

    @ViewBuilder private var runner: some View {
        if let name = runnerName {
            HStack(spacing: MB.Space.s) {
                MBPortrait(face: runnerFace.map { MBArtKey.face($0) }, name: name, mood: nil, size: .xs, label: name, ring: .none)
                Text(name).mbText(.caption, color: MB.ink).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: MB.Space.s) {
                MBIconView(.person, size: 16, color: MB.inkFaint)
                Text("You run it").mbText(.caption, color: MB.ink)
            }
        }
    }

    private var route: CompanyRoute {
        if case .appointManager = action { return CompanyRoute.companyAt(line.id, .staff) }
        return CompanyRoute.company(line.id)
    }

    private var actionTint: Color {
        if case .fix = action { return MB.loss }
        return MB.brass
    }

    private var actionLink: some View {
        let title: String = StructureWords.actionTitle(action)
        return Button { MBHaptics.play(.tick); store.push(route) } label: {
            Text(title).mbText(.buttonS, color: actionTint)
                .lineLimit(2).multilineTextAlignment(.leading)
                .padding(.horizontal, MB.Space.l).padding(.vertical, MB.Space.s)
                .frame(minHeight: 36)
                .background(Capsule().fill(actionTint.opacity(0.14)))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(title + ", " + line.name)
        .accessibilityIdentifier("chain-location-\(line.id)")
    }
}

struct ChainAddLocation: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: Chains.Summary
    var currency: Currency
    @State private var newCity = ""
    @State private var quote: ChainLocations.Quote?
    @State private var quotedCity: String?

    var body: some View {
        let cities = engine.state.company(summary.stores.first?.id ?? 0).flatMap { engine.data.countries[$0.countryCode] }?.cities ?? []
        let cityID = newCity.isEmpty ? (cities.first?.id ?? "") : newCity
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Add a location").mbText(.cardTitle, color: MB.ink)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(cities) { c in
                        let n = summary.stores.filter { $0.cityName == c.name }.count
                        MBChip(title: c.name + (n > 0 ? " · \(n)" : ""), isSelected: c.id == cityID) { newCity = c.id }
                    }
                }
            }
            .scrollIndicators(.hidden)
            if quotedCity != cityID {
                MBSkeletonCard(kind: .wide)
            } else if let q = quote {
                quoteBody(q)
            } else {
                Text("A location is not possible in that city.").mbText(.caption, color: MB.inkFaint)
            }
        }
        .padding(MB.Space.l)
        .mbCard()
        .task(id: cityID) {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            quote = store.engine?.locationQuote(chainID: summary.id, cityID: cityID)
            quotedCity = cityID
        }
    }

    @ViewBuilder private func quoteBody(_ q: ChainLocations.Quote) -> some View {
        let available = Payments.liquid(engine.state)
        let vote: Int? = summary.stores.first.flatMap { ManagerModel.boardGate(engine.state, kind: "open", companyID: $0.id) }
        Text(q.name).mbText(.name, color: MB.ink)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.s), GridItem(.flexible(), spacing: MB.Space.s)], spacing: MB.Space.s) {
            tile("Fit-out and equipment", currency.short(q.fitOut))
            tile("Rent a month", currency.short(q.monthlyRent))
            tile("Deposit", currency.short(q.deposit))
            tile("Licences", currency.short(q.licences))
            tile("Total now", currency.short(q.total), role: .bigFigure)
            tile("You have available", store.money(available))
        }
        Text(q.managerFromChain ? "The chain team appoints its manager." : "Without a chain manager or CEO you appoint its manager yourself.")
            .mbText(.caption, color: MB.inkFaint)
        if let pct = vote {
            Text("The co-owners would vote this down (\(pct)% for it).").mbText(.caption, color: MB.caution)
        } else if available < q.total {
            Text("You need \(currency.short(q.total - available)) more.").mbText(.caption, color: MB.caution)
        }
        MBHoldButton(title: "Hold to open \(q.name)", doneTitle: "Opening", tone: .gold) { open(q) }
            .disabled(vote != nil || available < q.total)
    }

    private func tile(_ label: String, _ value: String, role: MBTextRole = .cardFigure) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(role, color: MB.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.m)
        .mbWell()
        .accessibilityElement(children: .combine)
    }

    private func open(_ q: ChainLocations.Quote) {
        switch store.act({ $0.openLocation(chainID: q.chainID, cityID: q.cityID) }) {
        case .success?:
            Task {
                try? await Task.sleep(for: .milliseconds(750))
                MBHaptics.play(.cardLand)
                MBSound.play(.toast)
            }
            store.show("\(q.name) is being set up.", tone: "good")
        case .failure(.notEnoughCash)?: MBHaptics.play(.refuse); store.show("You don't have enough for a new location.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("A new location is not possible here.", tone: "warn")
        }
    }
}
