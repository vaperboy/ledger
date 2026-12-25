import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct FundProjectScreen: View {
    @State private var model: FundingModel
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var pending: PendingAction?
    @State private var lend = 0
    @State private var ventureFailure: String?
    @State private var venture: CityVenture?

    init(ref: String) { _model = State(initialValue: FundingModel(ref: ref)) }

    private var look: PlayerLook { FundingLook.current }

    var body: some View {
        LookPage(title: title, detail: FundingWords.city(model.funding?.cityID)) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let f = model.funding {
                    if f.owned { privateProject(f) } else if FundingWords.isOld(f.kind) { oldLandmark(f) } else { publicProject(f) }
                } else {
                    switch model.phase {
                    case .unavailable(let why):
                        BuildNote(text: why)
                        FundingButton(label: "Try again", filled: false, id: "funding-retry") { Task { await model.load() } }
                    default:
                        MBSkeletonCard(kind: .hero)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("funding-page")
        .mbConfirm($pending)
        .task {
            await model.load()
            await loadVenture()
        }
    }

    private func loadVenture() async {
        guard let f = model.funding, f.mine, f.status == .funded, let id = f.ventureID else { return }
        do {
            venture = try await OnlineBackend.shared.ventureMine().first { $0.id == id }
            ventureFailure = nil
        } catch {
            ventureFailure = FundingWords.refusal(error)
        }
    }

    @ViewBuilder private var ownerDeals: some View {
        if let ventureFailure { MBEmptyState.error(title: ventureFailure, retry: { Task { await loadVenture() } }) }
        if let venture, venture.role == .owner, venture.status == .built {
            if venture.canBuyOut, let price = venture.buyOut {
                FundingButton(label: "Buy the others out, \(money(price))", id: "funding-buy-out") {
                    pending = PendingAction(title: "Buy the others out?", message: "The building becomes yours alone.", button: "Buy", amount: Double(price),
                                            currency: store.engine?.homeCurrency) {
                        finish { await store.buyOutVenture(venture.id, online: online) }
                    }
                }
            }
            if venture.canSellToCity(now: now) {
                FundingButton(label: "Sell to the city", filled: false, id: "funding-sell-city") {
                    pending = PendingAction(title: "Sell to the city?", message: "The city pays less than a buyer would. The money is split between you.", button: "Sell") {
                        finish { await store.sellVentureToCity(venture.id, online: online) }
                    }
                }
            }
        }
    }

    private func finish(_ work: @escaping @MainActor () async -> String?) {
        Task { @MainActor in
            if let why = await work() {
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                await model.load()
                await loadVenture()
            }
        }
    }

    private var title: String {
        guard let f = model.funding else { return "Fund a project" }
        if f.owned { return f.mine ? "Your project" : "\(f.owner ?? "A player")\u{2019}s project" }
        return FundingWords.isOld(f.kind) ? f.label : "Fund a project"
    }

    private var now: Double { Date().timeIntervalSince1970 }
    private func money(_ v: Int) -> String { store.amount(Double(v)) }
    private func short(_ v: Int) -> String { store.compact(Double(v)) }

    private func raisedLine(_ f: CityFunding) -> String {
        let left: String = FundingWords.daysLeft(f.expiresAt, now: now).map { ", " + RealTimeWords.daysLeft($0) } ?? ""
        return "of \(money(f.target))\(left)"
    }

    private func share(_ amount: Int, _ f: CityFunding) -> Double { f.target > 0 ? Double(amount) / Double(f.target) : 0 }

    @ViewBuilder private func publicProject(_ f: CityFunding) -> some View {
        let players: Int = max(0, f.raised - f.stateShare)
        let shown: Int = max(f.raised, f.stateShare)
        FundingPicture(kind: f.kind)
        FundingHeading(title: f.label, detail: FundingWords.line(f))
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(money(shown)).mbText(.bigFigure, color: look.ink)
            RealTimeLabel(raisedLine(f), color: look.soft)
            FundingBar(first: share(f.stateShare, f), second: share(players, f), firstColour: FundingColours.government, secondColour: look.accent)
            HStack(spacing: MB.Space.m) {
                legend("Government \(short(f.stateShare))", FundingColours.government)
                legend("Players \(short(players))", look.accent)
            }
        }
        VStack(alignment: .leading, spacing: 0) {
            FundingSection(title: "Who gave", side: f.givers == 1 ? "1 player" : "\(f.givers) players")
            if f.stateShare > 0 && !f.funders.contains(where: { $0.state }) {
                governmentRow(f, amount: f.stateShare)
            }
            ForEach(Array(f.funders.enumerated()), id: \.offset) { (_: Int, funder: CityFunder) in
                if funder.state { governmentRow(f, amount: funder.amount) } else { funderRow(funder, f) }
            }
        }
        actions(f)
    }

    private func legend(_ text: String, _ colour: Color) -> some View {
        HStack(spacing: MB.Space.xs) {
            Circle().fill(colour).frame(width: 8, height: 8)
            Text(text).mbText(.caption, color: look.ink)
        }
    }

    private func governmentRow(_ f: CityFunding, amount: Int) -> some View {
        let percent: String = FundingWords.percent(f.target > 0 ? amount * 1000 / f.target : 0)
        return FundingRow(title: "The government", detail: "\(percent) of it, on its own land", value: short(amount), under: percent) {
            FundingIcon(icon: .building, fill: FundingColours.government)
        }
    }

    private func funderRow(_ funder: CityFunder, _ f: CityFunding) -> some View {
        let name: String = funder.name ?? "A player"
        let detail: String = funder.computer == true ? "Computer-run company" : funder.tier.map { FundingWords.funderTitle($0) } ?? ""
        return FundingRow(title: funder.mine ? "\(name) (you)" : name, detail: detail, value: money(funder.amount),
                          under: FundingWords.percent(f.target > 0 ? funder.amount * 1000 / f.target : 0)) {
            PlayerFace(identity: PlayerIdentity(id: name, name: name, isYou: funder.mine), size: 40)
        }
    }

    @ViewBuilder private func actions(_ f: CityFunding) -> some View {
        if f.status == .funded {
            if let ready = f.readyAt {
                RealTimeLabel("It is paid for. Ready \(RealTimeWords.when(Date(timeIntervalSince1970: ready))).", role: .body)
            } else {
                BuildNote(text: "It is paid for.")
            }
        }
        if f.takesPledges {
            NavigationLink { FundingPledgeScreen(model: model) } label: { FundingFace(label: "Fund this project") }
                .buttonStyle(MBScalePressStyle(scale: 0.97))
                .accessibilityIdentifier("funding-fund")
        }
        if f.status == .open || f.status == .unstarted {
            NavigationLink { FundingInviteScreen(model: model) } label: { FundingFace(label: "Invite friends", filled: false) }
                .buttonStyle(MBScalePressStyle(scale: 0.97))
                .accessibilityIdentifier("funding-invite")
        }
        if f.status == .funded, let place = f.placeID {
            NavigationLink { FundingPlaqueScreen(placeID: place) } label: { FundingFace(label: "See the plaque") }
                .buttonStyle(MBScalePressStyle(scale: 0.97))
                .accessibilityIdentifier("funding-plaque")
        }
        ownerDeals
        if f.canWithdraw {
            FundingButton(label: "Take mine back", filled: false, id: "funding-withdraw") { askWithdraw(f) }
                .disabled(model.busy)
        }
    }

    private func askWithdraw(_ f: CityFunding) {
        pending = PendingAction(title: "Take your pledge back?", message: "\(money(f.myPledge)) comes back to you.", button: "Take it back", alwaysAsk: true) {
            Task { await model.withdraw(online: online, store: store) }
        }
    }

    @ViewBuilder private func oldLandmark(_ f: CityFunding) -> some View {
        let players: Int = max(0, f.raised - f.stateShare)
        FundingPicture(kind: f.kind)
        Text("Bring the \(f.label.lowercased()) back").mbText(.screenTitle, color: look.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        VStack(spacing: MB.Space.xs) {
            FundingBar(first: share(f.stateShare, f), second: share(players, f), firstColour: FundingColours.government.opacity(0.6), secondColour: look.accent)
            HStack {
                Text("\(short(max(f.raised, f.stateShare))) of \(short(f.target))").mbText(.bodyStrong, color: look.ink)
                Spacer(minLength: MB.Space.s)
                if let days = FundingWords.daysLeft(f.expiresAt, now: now) { RealTimeLabel(RealTimeWords.daysLeft(days), color: look.soft) }
            }
        }
        plaqueCard(f)
        BuildNote(text: oldWords(f))
        HStack(alignment: .top) {
            ForEach(CityFunderBadge.Tier.allCases, id: \.self) { (t: CityFunderBadge.Tier) in
                if let needed = model.badge?.threshold(t) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(FundingWords.tier(t)).mbText(.cardTitle, color: look.ink)
                        Text(short(needed)).mbText(.caption, color: look.soft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        HStack(spacing: MB.Space.s) {
            if f.canWithdraw {
                FundingButton(label: "Take mine back", filled: false, id: "funding-withdraw") { askWithdraw(f) }
                    .disabled(model.busy)
            }
            if f.takesPledges {
                NavigationLink { FundingPledgeScreen(model: model) } label: { FundingFace(label: f.myPledge > 0 ? "Give more" : "Give") }
                    .buttonStyle(MBScalePressStyle(scale: 0.97))
                    .accessibilityIdentifier("funding-fund")
            }
        }
        if f.status == .open || f.status == .unstarted {
            NavigationLink { FundingInviteScreen(model: model) } label: { FundingFace(label: "Invite friends", filled: false) }
                .buttonStyle(MBScalePressStyle(scale: 0.97))
                .accessibilityIdentifier("funding-invite")
        }
        if f.status == .funded, let place = f.placeID {
            NavigationLink { FundingPlaqueScreen(placeID: place) } label: { FundingFace(label: "See the plaque", filled: false) }
                .buttonStyle(MBScalePressStyle(scale: 0.97))
                .accessibilityIdentifier("funding-plaque")
        }
    }

    private func oldWords(_ f: CityFunding) -> String {
        var words: [String] = ["Nobody owns it."]
        if let days = f.workDays { words.append("It opens \(RealTimeWords.days(max(1, days / 7))) after it is paid for.") }
        if let lift = f.liftPercent { words.append("Shops nearby get \(Figures.percentPoints(Double(lift), decimals: 0)) more passers-by.") }
        words.append("Not enough in time: everyone is paid back.")
        return words.joined(separator: " ")
    }

    private func plaqueCard(_ f: CityFunding) -> some View {
        let givers: [CityFunder] = f.funders.filter { !$0.state }
        let top: [CityFunder] = Array(givers.filter { !$0.mine }.prefix(2))
        let rest: [CityFunder] = givers.filter { (g: CityFunder) -> Bool in !g.mine && !top.contains(g) }
        let ink: Color = FundingColours.plaqueInk
        var rows: [(String, Int)] = [("City of \(FundingWords.city(f.cityID))", f.stateShare)]
        rows += top.map { ($0.name ?? "A player", $0.amount) }
        if f.myPledge > 0 { rows.append(("You", f.myPledge)) }
        if !rest.isEmpty { rows.append(("and \(rest.count) more", rest.reduce(0) { $0 + $1.amount })) }
        return VStack(spacing: MB.Space.xs) {
            Text("THE PLAQUE").mbText(.caption, color: ink)
            ForEach(Array(rows.enumerated()), id: \.offset) { (_: Int, row: (String, Int)) in
                HStack {
                    Text(row.0).mbText(.bodyStrong, color: ink).lineLimit(1)
                    Spacer(minLength: MB.Space.s)
                    Text(short(row.1)).mbText(.bodyStrong, color: ink)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
            .fill(FundingColours.plaque))
        .accessibilityIdentifier("funding-plaque-card")
    }

    private func step(_ f: CityFunding) -> Int { max(f.smallestPledge, f.target / 20) }

    private func lending(_ f: CityFunding) -> Int {
        let wanted: Int = lend > 0 ? lend : max(f.smallestPledge, f.target / 10)
        return min(max(wanted, f.smallestPledge), f.remaining)
    }

    @ViewBuilder private func privateProject(_ f: CityFunding) -> some View {
        FundingPicture(kind: f.kind, height: 120)
        FundingHeading(title: f.label, detail: FundingWords.line(f))
        if !f.mine, let fundingID = f.fundingID { AuthorSafetyButton(author: ContentAuthor(kind: .funding, ref: fundingID, name: f.owner ?? "this player")) }
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(money(f.raised)).mbText(.bigFigure, color: look.ink)
                RealTimeLabel(raisedLine(f), color: look.soft)
            }
            FundingBar(first: share(f.raised, f), firstColour: look.accent, secondColour: look.accent)
        }
        if f.takesPledges && !f.mine { loanCard(f) }
        VStack(alignment: .leading, spacing: 0) {
            FundingSection(title: "Already in", side: f.givers == 1 ? "1 person" : "\(f.givers) people")
            if f.givers == 0 { BuildNote(text: "Nobody has lent yet.") }
            if f.funders.count > 1 { together(f) } else {
                ForEach(Array(f.funders.enumerated()), id: \.offset) { (_: Int, funder: CityFunder) in funderRow(funder, f) }
            }
        }
        if f.takesPledges && !f.mine {
            let amount: Int = lending(f)
            FundingButton(label: "Lend \(money(amount))", id: "funding-fund") {
                pending = PendingAction(title: "Lend \(money(amount))?",
                                        message: "This is a loan, not a gift. It is held until \(money(f.target)) is reached, and paid back first when the place is sold.",
                                        button: "Lend", alwaysAsk: true) {
                    Task { _ = await model.pledge(amount, online: online, store: store) }
                }
            }
            .disabled(model.busy || Double(amount) > (store.engine?.state.cash ?? 0))
        }
        if f.status == .funded { BuildNote(text: "The money is raised and the work has started.") }
        ownerDeals
        if f.mine && f.status == .open {
            NavigationLink { FundingInviteScreen(model: model) } label: { FundingFace(label: "Invite friends") }
                .buttonStyle(MBScalePressStyle(scale: 0.97))
                .accessibilityIdentifier("funding-invite")
        }
        if f.canWithdraw {
            FundingButton(label: "Take mine back", filled: false, id: "funding-withdraw") { askWithdraw(f) }
                .disabled(model.busy)
        }
        if f.mine && f.status == .open {
            FundingButton(label: "Cancel the project", filled: false, id: "funding-cancel") {
                pending = PendingAction(title: "Cancel the project?", message: "Every pledge is paid back.", button: "Cancel the project", destructive: true) {
                    Task { await model.cancel(store: store) }
                }
            }
            .disabled(model.busy)
        }
    }

    private func together(_ f: CityFunding) -> some View {
        let names: [String] = f.funders.map { $0.mine ? "You" : ($0.name ?? "A player") }
        let title: String = names.count == 2 ? names.joined(separator: " and ") : "\(names[0]), \(names[1]) and \(names.count - 2) more"
        let detail: String = f.funders.prefix(2).map { short($0.amount) }.joined(separator: " and ")
        let total: Int = f.funders.reduce(0) { $0 + $1.amount }
        return FundingRow(title: title, detail: detail, value: FundingWords.percent(f.target > 0 ? total * 1000 / f.target : 0)) {
            HStack(spacing: -14) {
                ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { (_: Int, name: String) in
                    PlayerFace(identity: PlayerIdentity(id: name, name: name, isYou: name == "You"), size: 40)
                }
            }
        }
    }

    private func nudge(_ icon: MBIcon, _ label: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.s, color: look.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(look.tile))
                .contentShape(Circle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func loanCard(_ f: CityFunding) -> some View {
        let amount: Int = lending(f)
        let sale: Int = f.saleExample()
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            FundingSection(title: "This is a loan, not a gift")
            VStack(spacing: 0) {
                FundingRow(title: "You lend", detail: "Held until the \(short(f.target)) is reached", value: money(amount), ruled: false) { FundingIcon(icon: .tag) }
                HStack(spacing: MB.Space.s) {
                    Spacer()
                    nudge(.minus, "Less", "funding-less") { lend = max(f.smallestPledge, amount - step(f)) }
                    nudge(.plus, "More", "funding-more") { lend = min(f.remaining, amount + step(f)) }
                }
                .padding(.bottom, MB.Space.xs)
                if sale > 0 && f.landValue != nil {
                    FundingRow(title: "If it sells for \(short(sale))", detail: "Loans first, then land, then profit",
                               value: short(f.lenderReturn(lend: amount, sale: sale)), under: "you get about") { FundingIcon(icon: .chartUp) }
                }
                FundingRow(title: "If it sells for less than \(short(f.target))", detail: "You get less back", ruled: false) { FundingIcon(icon: .close) }
            }
            .padding(.horizontal, MB.Space.m)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
        }
    }
}
