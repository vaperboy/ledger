import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct SetupChecklistSummary: ScreenSummary {
    enum ActionKind: Equatable {
        case papers(docIDs: [String], fee: Double)
        case review
        case rent
        case buy(equipmentID: String)
        case line
        case order
        case hire
        case stock
        case loan(amount: Double)
        case none
    }

    struct Item: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var detail: String
        var isDone: Bool
        var cost: Double
        var action: ActionKind
        var refused: Bool
    }

    var items: [Item]
    var done: Int
    var total: Int
    var toSpend: Double
    var stillNeeded: Double
    var openingDays: Int?
    var isFresh: Bool

    static func make(_ e: GameEngine, companyID: Int) -> SetupChecklistSummary {
        let co = e.state.company(companyID)
        let raw: [OpeningChecklist.Item] = e.openingChecklist(companyID: companyID)
        let needsPlace: Bool = {
            guard let kind = e.tradeInfo(companyID: companyID)?.premisesKind else { return false }
            return kind != "none"
        }()
        var items: [Item] = raw.filter { (it: OpeningChecklist.Item) -> Bool in !it.id.hasPrefix("doc:") }.map { (it: OpeningChecklist.Item) -> Item in
            var action: ActionKind = .none
            if !it.isDone {
                if it.id == "prem" && needsPlace {
                    action = .rent
                } else if it.id.hasPrefix("eq:") {
                    action = .buy(equipmentID: String(it.id.dropFirst(3)))
                } else if it.id == "line" {
                    action = .line
                } else if it.id == "mw" {
                    action = .order
                } else if it.id == "team" {
                    action = .hire
                } else if it.id == "stock" {
                    let gap: Double = it.cost - e.state.cash
                    action = gap > 0 ? .loan(amount: (gap / 100).rounded(.up) * 100) : .stock
                }
            }
            return Item(id: it.id, title: it.title, detail: it.detail, isDone: it.isDone, cost: it.cost, action: action, refused: false)
        }
        if let first = raw.firstIndex(where: { (it: OpeningChecklist.Item) -> Bool in it.id.hasPrefix("doc:") }) {
            let before: Int = raw[..<first].filter { (it: OpeningChecklist.Item) -> Bool in !it.id.hasPrefix("doc:") }.count
            items.insert(papers(e, companyID: companyID, raw.filter { (it: OpeningChecklist.Item) -> Bool in it.id.hasPrefix("doc:") }), at: before)
        }
        let done: Int = items.filter { $0.isDone }.count
        let fresh: Bool = done == 0 && (co.map { e.state.week - $0.foundedWeek <= 1 } ?? false)
        let toSpend: Double = items.filter { !$0.isDone }.reduce(0) { $0 + $1.cost }
        return SetupChecklistSummary(
            items: items, done: done, total: items.count,
            toSpend: toSpend, stillNeeded: max(0, toSpend - e.state.cash),
            openingDays: e.daysToOpeningCheck(companyID: companyID),
            isFresh: fresh)
    }

    private static func papers(_ e: GameEngine, companyID: Int, _ docs: [OpeningChecklist.Item]) -> Item {
        let held = e.state.company(companyID)?.value("docs")
        let missing: [OpeningChecklist.Item] = docs.filter { (it: OpeningChecklist.Item) -> Bool in !it.isDone }
        var toApply: [String] = []
        var fee: Double = 0
        var refused = false
        for it in missing {
            let docID = String(it.id.dropFirst(4))
            let st: String = held?[docID]["st"].string ?? ""
            guard ["", "rejected", "lapsed"].contains(st) else { continue }
            refused = refused || st == "rejected"
            toApply.append(docID)
            fee += e.documentForm(companyID: companyID, documentID: docID)?.fee ?? it.cost
        }
        let action: ActionKind = missing.isEmpty ? .none : (toApply.isEmpty ? .review : .papers(docIDs: toApply, fee: fee))
        let named: [OpeningChecklist.Item] = missing.isEmpty ? docs : missing
        return Item(id: "papers", title: "Papers", detail: named.map { $0.title }.joined(separator: ", "), isDone: missing.isEmpty,
                    cost: missing.reduce(0) { $0 + $1.cost }, action: action, refused: refused)
    }
}

struct CompanySetupScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    var engine: GameEngine
    var company: Company
    @State private var summary: SetupChecklistSummary?
    @State private var sealShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s = summary {
                hero(s)
                heading(s)
                steps(s)
                figures(s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .task(id: tabActive ? store.revision : -1) { if tabActive { build() } }
    }

    private func build() {
        let next = SetupChecklistSummary.make(engine, companyID: company.id)
        guard let old = summary else {
            summary = next
            sealShown = next.total > 0 && next.done == next.total
            return
        }
        let before = Set(old.items.filter { $0.isDone }.map { $0.id })
        let turned = next.items.contains { $0.isDone && !before.contains($0.id) }
        let complete = next.total > 0 && next.done == next.total
        if turned {
            withAnimation(MBMotion.gauge) { summary = next }
            if complete && !sealShown {
                MBHaptics.play(.sealThud)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    withAnimation(MBMotion.reward) { sealShown = true }
                }
            } else {
                MBHaptics.play(.stamp)
                MBSound.play(.stamp)
            }
        } else if next != old {
            summary = next
        }
    }

    private func hero(_ s: SetupChecklistSummary) -> some View {
        CompanyPageHero(engine: engine, company: company)
            .overlay(alignment: .topTrailing) {
                if sealShown && s.done == s.total {
                    MBSeal(text: "Ready", feel: nil, cue: .stamp)
                        .padding(MB.Space.m)
                        .transition(.mbReward)
                }
            }
    }

    private func heading(_ s: SetupChecklistSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("\(s.done) of \(s.total) done").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            if s.isFresh {
                Text("\(company.name) is founded. These come before opening.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if s.done == s.total {
                Text("It opens once the paperwork is approved.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func steps(_ s: SetupChecklistSummary) -> some View {
        MBRowStack {
            ForEach(s.items) { (it: SetupChecklistSummary.Item) in
                if it.isDone { doneRow(it) } else { missingRow(it) }
            }
        }
    }

    private func figures(_ s: SetupChecklistSummary) -> some View {
        let cur: Currency = engine.currency(for: company)
        let days: String? = s.openingDays.map { (d: Int) -> String in Figures.counted(d, "day", "days") }
        var items: [CompanyFigureBand.Item] = [CompanyFigureBand.Item(value: cur.amount(s.toSpend), label: "left to spend")]
        if let days { items.append(CompanyFigureBand.Item(value: days, label: "earliest opening")) }
        items.append(CompanyFigureBand.Item(value: cur.amount(s.stillNeeded), label: "still needed"))
        return CompanyFigureBand(items: items)
    }

    private func icon(_ a: SetupChecklistSummary.ActionKind) -> MBIcon {
        switch a {
        case .papers, .review: return .document
        case .rent: return .bed
        case .buy: return .laptop
        case .line: return .factory
        case .order: return .cart
        case .hire: return .team
        case .stock: return .truck
        case .loan: return .bank
        case .none: return .coin
        }
    }

    private func missingRow(_ it: SetupChecklistSummary.Item) -> some View {
        MBRow(title: it.title, subtitle: it.detail.isEmpty ? nil : it.detail) {
            MBIconView(icon(it.action), size: MB.Icon.m, color: MB.brass)
        } trailing: {
            actionChip(it)
        }
        .accessibilityElement(children: .contain)
    }

    private func doneRow(_ it: SetupChecklistSummary.Item) -> some View {
        MBRow(title: it.title, subtitle: it.detail.isEmpty ? nil : it.detail) {
            MBIconView(.check, size: MB.Icon.m, color: MB.gain)
        } trailing: {
            MBIconView(.check, size: MB.Icon.s, color: MB.gain).accessibilityHidden(true)
        }
        .accessibilityValue("Done")
    }

    @ViewBuilder private func actionChip(_ it: SetupChecklistSummary.Item) -> some View {
        switch it.action {
        case .papers(let docIDs, let fee):
            step(fee > 0 ? engine.currency(for: company).compact(fee) : it.refused ? "Apply again" : "Get") { getPapers(docIDs) }
                .accessibilityLabel(fee > 0 ? "Apply for the papers, \(engine.currency(for: company).compact(fee))" : "Get the papers")
                .accessibilityIdentifier("setup-papers")
        case .review:
            MBStatusPill(text: "Under review", state: .live)
        case .rent:
            step("Rent in AirStay") { store.openAirStay(companyID: company.id) }
        case .buy(let equipmentID):
            step("Buy") { store.openMachineMarket(companyID: company.id, equipmentID: equipmentID) }
                .accessibilityLabel("Buy in the Marketplace")
        case .line:
            step("Set up") { setUpLines() }
                .accessibilityIdentifier("setup-production-line")
        case .hire:
            step("Hire now") { store.push(.hire(company.id)) }
                .accessibilityIdentifier("setup-hire")
        case .stock:
            step("Order") { orderStock() }
                .accessibilityIdentifier("setup-stock")
        case .order:
            step("Order") { store.push(.ops(company.id, OpsPart.equipment.rawValue)) }
        case .loan(let amount):
            step("Get a loan") { store.openBank(tab: .loans, applyLoan: amount > 0 ? amount : nil) }
        case .none:
            EmptyView()
        }
    }

    private func step(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title) { MBHaptics.play(.tick); action() }
            .buttonStyle(MBPrimaryButtonStyle(size: .compact))
            .mbFixedUnlessLarge()
    }

    private func getPapers(_ docIDs: [String]) {
        let id: Int = company.id
        var approved = 0
        var short = false
        for docID in docIDs {
            switch store.act({ $0.applyForDocument(companyID: id, documentID: docID) }) {
            case .ok?: approved += 1
            case .notEnoughCash?: short = true
            default: break
            }
        }
        if short {
            MBHaptics.play(.refuse)
            store.show("Not enough cash in \(company.name) for every fee.", tone: "warn")
        } else if approved > 0 {
            store.show("The papers are approved.", tone: "good")
        }
    }

    private func orderStock() {
        let id: Int = company.id
        if store.act({ $0.orderOpeningStock(companyID: id) }) == true {
            store.show("The first stock is ordered.", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("The stock cannot be ordered yet.", tone: "warn")
        }
    }

    private func setUpLines() {
        let id: Int = company.id
        store.buildAction("The production line is set up.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.setUpProductionLines(companyID: id)
        })
    }
}
