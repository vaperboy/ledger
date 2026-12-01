import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct SetupChecklistSummary: ScreenSummary {
    enum ActionKind: Equatable {
        case sign(docID: String)
        case review
        case rent
        case buy(equipmentID: String)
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
    var isChain: Bool
    var hasManager: Bool
    var isFresh: Bool

    static func make(_ e: GameEngine, companyID: Int) -> SetupChecklistSummary {
        let co = e.state.company(companyID)
        let raw: [OpeningChecklist.Item] = e.openingChecklist(companyID: companyID)
        let needsPlace: Bool = {
            guard let kind = e.tradeInfo(companyID: companyID)?.premisesKind else { return false }
            return kind != "none"
        }()
        let items: [Item] = raw.map { (it: OpeningChecklist.Item) -> Item in
            var action: ActionKind = .none
            var refused = false
            if !it.isDone {
                if it.id.hasPrefix("doc:") {
                    let docID = String(it.id.dropFirst(4))
                    let st: String = co?.value("docs")[docID]["st"].string ?? ""
                    refused = st == "rejected"
                    action = ["", "rejected", "lapsed"].contains(st) ? .sign(docID: docID) : .review
                } else if it.id == "prem" && needsPlace {
                    action = .rent
                } else if it.id.hasPrefix("eq:") {
                    action = .buy(equipmentID: String(it.id.dropFirst(3)))
                } else if it.id == "stockcash" {
                    let gap: Double = max(0, it.cost - (co?.cash ?? 0))
                    action = .loan(amount: gap > 0 ? (gap / 100).rounded(.up) * 100 : 0)
                }
            }
            return Item(id: it.id, title: it.title.tidyMoney, detail: it.detail.tidyMoney, isDone: it.isDone, cost: it.cost, action: action, refused: refused)
        }
        let done: Int = items.filter { $0.isDone }.count
        let fresh: Bool = done == 0 && (co.map { e.state.week - $0.foundedWeek <= 1 } ?? false)
        return SetupChecklistSummary(
            items: items, done: done, total: items.count,
            toSpend: items.filter { !$0.isDone }.reduce(0) { $0 + $1.cost },
            isChain: e.chainOf(companyID: companyID) != nil,
            hasManager: co?.managerID != nil,
            isFresh: fresh)
    }
}

struct CompanySetupScreen: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var summary: SetupChecklistSummary?
    @State private var signing: String?
    @State private var appointing = false
    @State private var managerCands: [Int] = []
    @State private var doneOpen = false
    @State private var sealShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s = summary {
                statusCard(s)
                ForEach(s.items.filter { !$0.isDone }) { (it: SetupChecklistSummary.Item) in
                    missingCard(it)
                        .transition(.mbCard)
                }
                if s.isChain { managerCard(s) }
                doneStrip(s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .task(id: store.revision) { build() }
        .mbSheet(isPresented: Binding(get: { signing != nil }, set: { if !$0 { signing = nil } }), detent: .fit) {
            if let id = signing { DocumentSignSheet(companyID: company.id, documentID: id) { signing = nil }.environment(\.outsidePalette, OutsidePalette.game).presentationBackground(.clear) }
        }
        .mbSheet(isPresented: $appointing, detent: .fit) {
            ManagerSheet(companyID: company.id, candidates: $managerCands).environment(store)
                .environment(\.outsidePalette, OutsidePalette.game).presentationBackground(.clear)
        }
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

    private func statusCard(_ s: SetupChecklistSummary) -> some View {
        let ready = s.done == s.total
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            if s.isFresh {
                Text("\(company.name) is founded. These come before opening.").mbText(.caption, color: MB.brass)
            }
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: s.total == 0 ? 1 : Double(s.done) / Double(s.total), label: "Set-up", tone: ready ? .gain : .brass, size: .s64, style: .segments(max(s.total, 1)))
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(ready ? "Ready to open" : "Before opening").mbText(.cardTitle, color: MB.ink)
                    Text("\(s.done) of \(s.total) done").mbText(.caption, color: MB.inkSoft)
                    if s.toSpend > 0.5 {
                        MBMoney(amount: s.toSpend, currency: engine.currency(for: company), role: .smallFigure, kind: .cost)
                        Text("still to spend").mbText(.caption, color: MB.inkSoft)
                    }
                    if ready {
                        Text("It opens once the paperwork is approved.").mbText(.caption, color: MB.inkSoft)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay(alignment: .topTrailing) {
            if sealShown && ready {
                MBSeal(text: "Ready", feel: nil, cue: .stamp)
                    .padding(MB.Space.m)
                    .transition(.mbReward)
            }
        }
    }

    private func icon(_ a: SetupChecklistSummary.ActionKind) -> MBIcon {
        switch a {
        case .sign, .review: return .document
        case .rent: return .bed
        case .buy: return .laptop
        case .loan: return .bank
        case .none: return .coin
        }
    }

    private func missingCard(_ it: SetupChecklistSummary.Item) -> some View {
        MBRow(title: it.title, subtitle: it.detail) {
            MBIconView(icon(it.action), size: 20, color: MB.brass)
                .frame(width: 36, height: 36)
                .background(Circle().fill(MB.brass.opacity(0.14)))
        } trailing: {
            actionChip(it)
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    @ViewBuilder private func actionChip(_ it: SetupChecklistSummary.Item) -> some View {
        switch it.action {
        case .sign(let docID):
            MBChip(title: it.refused ? "Apply again" : "Fill in") { signing = docID }
        case .review:
            MBStatusPill(text: "Under review", state: .live)
        case .rent:
            MBChip(title: "Rent in AirStay") { store.openAirStay(companyID: company.id) }
        case .buy(let equipmentID):
            MBChip(title: "Buy in TechPro") { store.openTechPro(companyID: company.id, equipmentID: equipmentID) }
        case .loan(let amount):
            MBChip(title: "Get a loan") { store.openBank(.personal, tab: .loans, applyLoan: amount > 0 ? amount : nil) }
        case .none:
            EmptyView()
        }
    }

    private func managerCard(_ s: SetupChecklistSummary) -> some View {
        MBRow(title: "Appoint a manager", subtitle: "The manager hires, orders stock and keeps to your budget (tight, normal or free). Without one, you do it all by hand.") {
            MBPortrait(face: nil, mood: nil, size: .s, label: "Manager", ring: .none)
        } trailing: {
            MBChip(title: s.hasManager ? "Open orders" : "Choose") { appointing = true }
        }
        .padding(MB.Space.l)
        .mbCard()
    }

    @ViewBuilder private func doneStrip(_ s: SetupChecklistSummary) -> some View {
        let done = s.items.filter { $0.isDone }
        if !done.isEmpty {
            VStack(spacing: 0) {
                Button {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { doneOpen.toggle() }
                } label: {
                    HStack {
                        Text("Done (\(done.count))").mbText(.name, color: MB.ink)
                        Spacer()
                        MBIconView(.chevron, size: 14, color: MB.inkSoft)
                            .rotationEffect(.degrees(doneOpen ? 90 : 0))
                    }
                    .padding(MB.Space.l)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if doneOpen {
                    VStack(spacing: 0) {
                        ForEach(Array(done.enumerated()), id: \.element.id) { (n: Int, it: SetupChecklistSummary.Item) in
                            MBRow(title: it.title, subtitle: it.detail) {
                                MBIconView(.check, size: 16, color: MB.gain)
                            } trailing: {
                                EmptyView()
                            }
                            .padding(.horizontal, MB.Space.l)
                            .padding(.vertical, MB.Space.s)
                            .transition(.mbCard.animation(MBMotion.enter.delay(Double(n) * MBMotion.stagger)))
                        }
                    }
                    .padding(.bottom, MB.Space.s)
                }
            }
            .mbCard(lift: .flat)
        }
    }
}
