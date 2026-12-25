import Countries
import SwiftUI
import GameCore
import Finance
import Businesses
import Simulation
import Events

struct CloseAsk: Identifiable, Hashable {
    let id = UUID()
    var companyID: Int
    var name: String
    var tradeID: String
    var staff: Int
    var currency: Currency
    var toOwner: Double
    var fromAccount: Double
    var alone: Bool
    var saleValue: Double
    var debts: Double
    var loans: Double

    static func == (a: CloseAsk, b: CloseAsk) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct CloseReceipt: Equatable {
    struct Line: Equatable, Identifiable {
        var id: String { label }
        var label: String
        var amount: Double
    }

    var lines: [Line]
    var isPaying: Bool
    var total: Double

    static func make(_ t: GameEngine.WindUpTerms) -> CloseReceipt {
        var lines: [Line] = [Line(label: "Equipment, stock, deposits and last takings", amount: t.saleValue)]
        if t.loans > 0.5 { lines.append(Line(label: "Loans paid back", amount: -t.loans)) }
        if t.bills > 0.5 { lines.append(Line(label: "Bills paid", amount: -t.bills)) }
        if t.fromAccount > 0 {
            return CloseReceipt(lines: lines, isPaying: true, total: t.fromAccount)
        }
        let others: Double = max(0, t.saleValue - t.debts) - t.toOwner
        if others > 0.5 { lines.append(Line(label: "Other owners' share", amount: -others)) }
        return CloseReceipt(lines: lines, isPaying: false, total: t.toOwner)
    }
}

struct CompanyCloseForGoodPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var ask: CloseAsk?
    @State private var keepMachines = false

    var body: some View {
        MBTaskPage(title: "Close for good", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID), let terms = e.windUpTerms(companyID: companyID, keepingMachines: keepMachines) {
                content(e, co, terms)
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .navigationDestination(item: $ask) { (a: CloseAsk) in
            CompanyCloseConfirmPage(ask: a, keepMachines: keepMachines).environment(store)
        }
    }

    private func content(_ e: GameEngine, _ co: Company, _ terms: GameEngine.WindUpTerms) -> some View {
        let cur: Currency = e.currency(for: co)
        let receipt: CloseReceipt = CloseReceipt.make(terms)
        let staff: Int = e.state.staff(of: co).count
        let canSell: Bool = CompanySale.canSell(e.state, companyID: co.id)
        let refusal: String? = e.windUpRefusal(companyID: co.id)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            CompanyPageArt(height: 240) { MBArt(.file("moment.exit")) }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Say goodbye to \(co.name)?").mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(canSell ? "This cannot be undone. You could also sell it." : "This cannot be undone.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if let refusal {
                    Text(refusal).mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("close-refused")
                }
                if staff > 0 {
                    Text(staff == 1 ? "1 person loses their job." : "\(staff) people lose their jobs.").mbText(.body, color: MB.inkSoft)
                }
            }
            MBRowStack(inset: 0) {
                ForEach(receipt.lines) { (line: CloseReceipt.Line) in
                    MBRow(title: line.label, trailing: {
                        Text((line.amount < 0 ? "\u{2212}" : "+") + cur.amount(abs(line.amount))).mbText(.rowFigure, color: MB.ink).monospacedDigit()
                    })
                }
                MBRow(title: receipt.isPaying ? "You pay" : "You get", trailing: {
                    Text(cur.amount(receipt.total)).mbText(.rowFigure, color: receipt.isPaying ? MB.loss : MB.gain).monospacedDigit()
                })
            }
            .accessibilityIdentifier("close-receipt")
            if e.hasKeepableMachines(companyID: co.id) {
                MBChoiceRow(title: "Sell the machines myself as bargains", subtitle: "They leave the closing sum", selected: keepMachines) { keepMachines.toggle() }
                    .accessibilityIdentifier("close-keep-machines")
            }
        }
        .mbSheetFooter {
            HStack(spacing: MB.Space.m) {
                if canSell {
                    NavigationLink {
                        CompanySalePage(companyID: co.id).environment(store)
                    } label: {
                        Text("Sell it instead").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("company-sell-instead")
                }
                Button("Close for good") { open(e, co, terms) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("company-close")
                    .disabled(refusal != nil)
            }
        }
    }

    private func open(_ e: GameEngine, _ co: Company, _ terms: GameEngine.WindUpTerms) {
        ask = CloseAsk(companyID: co.id, name: co.name, tradeID: co.type, staff: e.state.staff(of: co).count, currency: e.currency(for: co),
                       toOwner: terms.toOwner, fromAccount: terms.fromAccount,
                       alone: e.boardVote(kind: "close", companyID: co.id).pushedThroughAlone,
                       saleValue: terms.saleValue, debts: terms.debts, loans: terms.loans)
    }

    static func leaveClosedCompany(_ store: GameStore, keepMachines: Bool) {
        store.popToRoot(store.tab)
        if keepMachines { store.push(.cityLife(.closingSale)) }
    }
}

struct CompanyCloseConfirmPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var ask: CloseAsk
    var keepMachines: Bool
    @State private var closed = false

    private var pays: Bool { ask.fromAccount > 0 }

    var body: some View {
        MBTaskPage(title: "Close for good", subtitle: ask.name) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                picture
                if closed { after } else { before }
            }
            .mbSheetFooter { buttons }
        }
        .mbBack(closed ? { toGroup() } : nil)
        .swipeBackEnabled(canStep: { closed }, step: { toGroup() })
        .modifier(CompanyColours(companyID: ask.companyID))
    }

    @ViewBuilder private var picture: some View {
        if let e = store.engine, let co = e.state.company(ask.companyID) {
            let face: CompanyFace = CompanyFace.of(e, co)
            let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
            ZStack {
                CompanyBackdrop(backdropID: face.backdropID, tradeID: face.tradeID)
                    .saturation(closed ? 0 : 1)
                LogoTile(logoID: face.logoID, tradeID: face.tradeID, hue: face.hue, mark: face.mark, size: 96)
                    .saturation(closed ? 0 : 1)
                if closed {
                    MBSeal(text: "Closed", tone: .gold, feel: nil, cue: nil)
                        .scaleEffect(1.8)
                        .rotationEffect(.degrees(-10))
                        .transition(.scale(scale: 1.4).combined(with: .opacity))
                }
            }
            .frame(height: 190)
            .frame(maxWidth: .infinity)
            .clipShape(shape)
            .accessibilityHidden(true)
        }
    }

    private var before: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            heading("Close \(ask.name) for good?", "This cannot be undone.")
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                figure(pays ? "\u{2212}" + ask.currency.amount(ask.fromAccount) : ask.currency.amount(ask.toOwner), pays ? MB.loss : MB.ink)
                note(pays ? "Its debts take \(ask.currency.amount(ask.fromAccount)) from your account. You receive about \(ask.currency.amount(0))."
                          : "you receive about")
            }
            CompanyFacts(facts: facts(leaving: ask.staff == 1 ? "loses their job" : "lose their jobs"))
        }
    }

    private var after: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            heading("\(ask.name) is closed.", "Its things are sold and its debts are paid.")
            if ask.alone { note("The other owners did not want this.") }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                figure(pays ? "\u{2212}" + ask.currency.amount(ask.fromAccount) : "+" + ask.currency.amount(ask.toOwner), pays ? MB.loss : MB.gain)
                note(pays ? "paid from your account" : "paid into your account")
            }
            CompanyFacts(facts: facts(leaving: ask.staff == 1 ? "has left" : "have left"))
        }
    }

    private func heading(_ title: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            note(line)
        }
    }

    private func figure(_ text: String, _ color: Color) -> some View {
        Text(text).mbText(.pageFigure, color: color).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
    }

    private func note(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private func facts(leaving: String) -> [CompanyFact] {
        var out: [CompanyFact] = [CompanyFact(value: ask.currency.amount(ask.saleValue), label: "its things, sold")]
        out.append(CompanyFact(value: ask.debts > 0.5 ? "\u{2212}" + ask.currency.amount(ask.debts) : ask.currency.amount(0),
                               label: ask.loans > 0.5 ? "its loans and bills" : "its bills, paid"))
        if ask.staff > 0 { out.append(CompanyFact(value: ask.staff == 1 ? "1 person" : "\(ask.staff) people", label: leaving)) }
        return out
    }

    private var buttons: some View {
        VStack(spacing: MB.Space.s) {
            if closed {
                Button(keepMachines ? "Open the closing sale" : "Go to Group") { toGroup() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("company-closed-group")
                Button("See its last page") { lastPage() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("company-closed-last")
            } else {
                MBConfirmButton(title: pays ? "Close and pay \(ask.currency.amount(ask.fromAccount))" : "Close", doneTitle: "Closed",
                                tone: .danger, identifier: "company-close-hold") { close() }
                    .direct()
                Button("Cancel", role: .cancel) { dismiss() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("confirm-cancel")
            }
        }
    }

    private func close() {
        guard store.act({ $0.windUpCompany(companyID: ask.companyID, keepingMachines: keepMachines) }) == true else {
            MBHaptics.play(.refuse)
            store.show("\(ask.name) could not be closed.", tone: "warn")
            return
        }
        if ask.alone { store.act { $0.recordPushedThrough(companyID: ask.companyID) } }
        MBHaptics.play(.sealThud)
        withAnimation(MBMotion.enter) { closed = true }
    }

    private func toGroup() {
        CompanyCloseForGoodPage.leaveClosedCompany(store, keepMachines: keepMachines)
        if !keepMachines { store.selectTab(.group) }
    }

    private func lastPage() {
        store.popToRoot(store.tab)
        store.push(.company(ask.companyID))
    }
}
