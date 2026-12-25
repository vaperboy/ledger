import Countries
import SwiftUI
import GameCore
import Simulation

enum HomeFlipStage: String {
    case worn = "Worn", working = "In work", finished = "Finished"

    static func of(_ flip: HomeFlip) -> HomeFlipStage {
        if flip.status == "working" { return .working }
        if flip.status == "finished" || (flip.status == "sold" && flip.level != nil) { return .finished }
        return .worn
    }

    var pictureSuffix: String? { self == .worn ? "worn" : (self == .working ? "work" : nil) }
    var saturation: Double { self == .worn ? 0.25 : (self == .working ? 0.6 : 1) }
    var brightness: Double { self == .worn ? -0.08 : 0 }
}

struct HomeFlipPhoto: View {
    let design: String
    let stage: HomeFlipStage

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            let own: ArtSource? = HomePictures.photo(design: design, stage: stage.pictureSuffix)
            HomePhoto(source: own ?? HomePictures.photo(design: design), ratio: 1.6, fills: true)
                .saturation(own == nil ? stage.saturation : 1)
                .brightness(own == nil ? stage.brightness : 0)
            Text(stage.rawValue).mbText(.caption, color: MB.inkSoft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stage.rawValue)
    }
}

struct HomeFlipList: View {
    enum Part: Sendable { case offers, mine }

    let country: String
    var part: Part = .offers
    let open: (String) -> Void
    var loaded: ((HomeFlipBoard) -> Void)? = nil
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var board: HomeFlipBoard?
    @State private var problem: String?

    var body: some View {
        VStack(spacing: MB.Space.m) {
            HomeNotice(text: problem)
            if !online.isSignedIn {
                if part == .offers { MBEmptyState.nothingFound(title: "Sign in to see run-down homes.") }
            } else if let board {
                let running: [HomeFlip] = board.mine.filter { $0.status != "sold" }
                let sold: [HomeFlip] = board.mine.filter { $0.status == "sold" }
                switch part {
                case .offers: section("Run-down homes", board.offers)
                case .mine:
                    if !running.isEmpty { pictured("Your renovations", running) }
                    if !sold.isEmpty { pictured("Sold", sold) }
                }
            }
        }
        .task(id: country) { await refresh() }
        .accessibilityIdentifier("homes-flip")
    }

    @ViewBuilder private func section(_ title: String, _ flips: [HomeFlip]) -> some View {
        HomeHeading(text: title)
        ForEach(flips) { (f: HomeFlip) in
            Button { open(f.id) } label: {
                MBRow(title: f.title, subtitle: line(f), chevron: true) { Text(figure(f)).mbText(.rowFigure, color: MB.ink) }
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("home-flip-" + f.id)
        }
    }

    private func pictured(_ title: String, _ flips: [HomeFlip]) -> some View {
        VStack(spacing: 0) {
            Text(title).mbFace(15, 800, MB.gain).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, MB.Space.xs)
            ForEach(flips) { (f: HomeFlip) in
                MBHairline()
                picturedRow(f)
            }
        }
    }

    private func picturedRow(_ f: HomeFlip) -> some View {
        let stage: HomeFlipStage = .of(f)
        let own: ArtSource? = HomePictures.photo(design: f.design, stage: stage.pictureSuffix)
        let cur: Currency? = store.engine?.homeCurrency
        let figure: String = f.profit.map { (p: Double) -> String in (p >= 0 ? "+" : "\u{2212}") + (cur?.amount(abs(p)) ?? "") } ?? (cur?.amount(f.price) ?? "")
        let label: String = f.profit.map { (p: Double) -> String in p >= 0 ? "profit" : "loss" } ?? "you paid"
        let status: String = f.status == "sold" ? "Sold" : (stage == .worn ? "Worn, work not started" : stage.rawValue)
        return Button { open(f.id) } label: {
            HStack(spacing: MB.Space.m) {
                HomePhoto(source: own ?? HomePictures.photo(design: f.design), ratio: 1, fills: true)
                    .saturation(own == nil ? stage.saturation : 1)
                    .brightness(own == nil ? stage.brightness : 0)
                    .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.title).mbFace(16, 800, MB.ink).lineLimit(2)
                    Text(f.district).mbFace(13, 500, MB.inkSoft)
                    Text(status).mbFace(13, 700, stage == .working ? MB.gain : MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(figure).mbFace(16, 800, (f.profit ?? -1) >= 0 ? MB.gain : MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                    Text(label).mbFace(13, 500, MB.inkSoft)
                }
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .padding(.vertical, MB.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-flip-" + f.id)
    }

    private func line(_ f: HomeFlip) -> String {
        let stage: String = f.status == "offered" ? "Condition \(f.condition) of 100" : (f.status == "sold" ? "Sold" : HomeFlipStage.of(f).rawValue)
        return f.district + " \u{00B7} " + stage
    }

    private func figure(_ f: HomeFlip) -> String {
        let cur = store.engine?.homeCurrency
        if let profit = f.profit { return cur?.compact(profit) ?? "" }
        return cur?.compact(f.price) ?? ""
    }

    private func refresh() async {
        guard online.isSignedIn else { return }
        await online.bookSettlements(store: store)
        do {
            let found: HomeFlipBoard = try await online.service.homeFlips(country: country)
            board = found
            loaded?(found)
            problem = nil
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }
}

struct HomeFlipPage: View {
    let flipID: String
    let country: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var flip: HomeFlip?
    @State private var contractors: [HomeFlipContractor] = []
    @State private var warehouse = false
    @State private var contractor: HomeFlipContractor?
    @State private var quoted: [HomeFlipPlan] = []
    @State private var quotedFor: String?
    @State private var problem: String?
    @State private var pending: PendingAction?
    @State private var busy = false

    var body: some View {
        MBScroll {
            if let f = flip {
                content(f)
            }
            HomeNotice(text: problem)
        }
        .mbScreen(title: flip?.title ?? "Home", subtitle: flip?.district ?? "")
        .mbConfirm($pending)
        .task { await refresh() }
        .task(id: contractor?.id) { await quote() }
    }

    private func money(_ value: Double) -> String { store.engine?.homeCurrency.compact(value) ?? "" }

    @ViewBuilder private func content(_ f: HomeFlip) -> some View {
        let stage: HomeFlipStage = .of(f)
        if stage == .finished {
            HStack(spacing: MB.Space.s) {
                HomeFlipPhoto(design: f.design, stage: .worn)
                HomeFlipPhoto(design: f.design, stage: .finished)
            }
        } else {
            HomeFlipPhoto(design: f.design, stage: stage)
        }
        VStack(spacing: 0) {
            HomeFigure(label: f.status == "offered" ? "Price" : "Paid for it", value: money(f.price))
            HomeFigure(label: "This street pays up to", value: money(f.ceiling))
            HomeFigure(label: "Condition", value: "\(f.condition) of 100")
            if f.spent > 0 { HomeFigure(label: "Money put in", value: money(f.spent)) }
            if let sale = f.sale { HomeFigure(label: "Sold for, after the fee", value: money(sale)) }
            if let profit = f.profit { HomeFigure(label: profit >= 0 ? "Profit" : "Loss", value: money(abs(profit))) }
            if !f.faults.isEmpty { HomeFigure(label: "Faults", value: f.faults.map { $0.capitalized }.joined(separator: ", ")) }
            if f.inspected && f.faults.isEmpty { HomeFigure(label: "Faults", value: "None") }
            if let name = f.contractor { HomeFigure(label: "Work by", value: name) }
        }
        if !f.inspected && (f.status == "offered" || f.status == "owned") {
            Button("Inspect for " + money(f.inspectFee)) { ask(f, .inspect, "Inspect for " + money(f.inspectFee), "Damp, wiring and roof are checked.", "Inspect") }
                .buttonStyle(MBSecondaryButtonStyle())
                .disabled(busy)
                .accessibilityIdentifier("home-flip-inspect")
        }
        switch f.status {
        case "offered":
            Button("Buy for " + money(f.price)) { ask(f, .buy, "Buy for " + money(f.price), f.title, "Buy") }
                .buttonStyle(MBPrimaryButtonStyle())
                .disabled(busy)
                .accessibilityIdentifier("home-flip-buy")
        case "owned":
            works(f)
            sell(f, label: "Sell as it is for ")
        case "working":
            working(f)
        case "finished":
            sell(f, label: "Sell for ")
        default:
            EmptyView()
        }
    }

    @ViewBuilder private func works(_ f: HomeFlip) -> some View {
        if !contractors.isEmpty {
            HomeHeading(text: "Who does the work")
            MBHScroll {
                MBChip(title: "Local firm", isSelected: contractor == nil) { contractor = nil }
                ForEach(contractors) { (c: HomeFlipContractor) in
                    MBChip(title: c.mine ? c.name + " (yours)" : c.name, isSelected: contractor == c) { contractor = c }
                }
            }
        }
        MBRow(title: "Use my warehouse", subtitle: "Materials you hold come off the price", trailing: {
            MBSwitch(isOn: $warehouse, label: "Use my warehouse")
                .accessibilityIdentifier("home-flip-warehouse")
        })
        let plans: [HomeFlipPlan] = contractor == nil ? f.plans : (quotedFor == contractor?.id ? quoted : [])
        ForEach(plans) { (plan: HomeFlipPlan) in
            HomeHeading(text: HomeFlipPlan.title(plan.level))
            VStack(spacing: 0) {
                ForEach(plan.materials) { (m: HomeFlipMaterial) in
                    HomeFigure(label: "\(Int(m.quantity)) \(m.good)", value: money(m.cost))
                }
                HomeFigure(label: "Labour", value: money(plan.labour))
                if plan.faultCost > 0 { HomeFigure(label: "Known faults", value: money(plan.faultCost)) }
                HomeFigure(label: "To pay now", value: money(plan.total + plan.faultCost))
                HomeFigure(label: "Time", value: RealTimeWords.days(plan.weeks))
                HomeFigure(label: "Worth after", value: money(plan.after))
            }
            Button("Start " + HomeFlipPlan.title(plan.level).lowercased()) {
                ask(f, .start(level: plan.level, contractor: contractor, warehouse: warehouse), HomeFlipPlan.title(plan.level),
                    money(plan.total + plan.faultCost) + (warehouse ? " less your materials" : "") + ". No money comes back if you stop the work.", "Start")
            }
            .buttonStyle(MBSecondaryButtonStyle())
            .disabled(busy)
            .accessibilityIdentifier("home-flip-start-\(plan.level)")
        }
    }

    @ViewBuilder private func working(_ f: HomeFlip) -> some View {
        if let seconds = f.secondsLeft, seconds > 0 {
            RealTimeLabel("Ready in " + RealTimeWords.wait(seconds), role: .body, color: MB.ink)
        }
        if f.extraDue > 0 { HomeFigure(label: "Extra for faults found", value: money(f.extraDue)) }
        if (f.secondsLeft ?? 0) <= 0 {
            Button(f.extraDue > 0 ? "Pay \(money(f.extraDue)) and finish" : "Finish the work") { ask(f, .finish, "Finish the work", f.title, "Finish") }
                .buttonStyle(MBPrimaryButtonStyle())
                .disabled(busy)
                .accessibilityIdentifier("home-flip-finish")
        }
        Button("Stop the work") { ask(f, .stop, "Stop the work", "What you paid for the work is lost.", "Stop", destructive: true) }
            .buttonStyle(MBNegativeButtonStyle())
            .disabled(busy)
            .accessibilityIdentifier("home-flip-stop")
    }

    @ViewBuilder private func sell(_ f: HomeFlip, label: String) -> some View {
        if let price = f.sellFor {
            Button(label + money(price)) { ask(f, .sell, "Sell for " + money(price), "After the fee.", "Sell", destructive: true) }
                .buttonStyle(MBNegativeButtonStyle())
                .disabled(busy)
                .accessibilityIdentifier("home-flip-sell")
        }
    }

    private func ask(_ f: HomeFlip, _ step: HomeFlipStep, _ title: String, _ message: String, _ button: String, destructive: Bool = false) {
        pending = PendingAction(title: title, message: message, button: button, destructive: destructive, alwaysAsk: true) {
            busy = true
            Task {
                do {
                    try await online.service.homeFlip(f.id, step: step)
                    MBHaptics.play(.sealThud)
                    problem = nil
                    await online.bookSettlements(store: store)
                } catch {
                    problem = (error as? OnlineError)?.errorDescription
                }
                await refresh()
                busy = false
            }
        }
    }

    private func quote() async {
        guard online.isSignedIn, let picked = contractor else { return }
        do {
            let plans: [HomeFlipPlan] = try await online.service.homeFlipPlans(flipID, contractor: picked)
            guard contractor == picked else { return }
            quoted = plans
            quotedFor = picked.id
            problem = nil
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }

    private func refresh() async {
        guard online.isSignedIn else { return }
        await quote()
        do {
            let board: HomeFlipBoard = try await online.service.homeFlips(country: country)
            flip = (board.mine + board.offers).first { $0.id == flipID }
            contractors = try await online.service.homeFlipContractors(country: flip?.countryCode ?? country)
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }
}
