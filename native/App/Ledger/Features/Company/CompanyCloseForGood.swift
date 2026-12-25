import Countries
import SwiftUI
import GameCore
import Finance
import Businesses
import Simulation
import Events

struct CloseAsk: Identifiable {
    let id = UUID()
    var companyID: Int
    var name: String
    var tradeID: String
    var staff: Int
    var currency: Currency
    var toOwner: Double
    var fromAccount: Double
    var alone: Bool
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
        .modifier(MBPopupModifier(key: "close-for-good", priority: .panel, active: ask != nil,
                                  draw: .drawer(title: "", detent: .page, bleed: false, paper: false),
                                  onClose: { ask = nil }, onDismiss: nil, card: { closeCard() }))
    }

    @ViewBuilder private func closeCard() -> some View {
        if let a = ask {
            CompanyCloseSheet(ask: a, commit: { commit(a) }, finish: { (ok: Bool) in finish(a, ok) }, cancel: { ask = nil })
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
                       alone: e.boardVote(kind: "close", companyID: co.id).pushedThroughAlone)
    }

    private func commit(_ a: CloseAsk) -> Bool {
        guard store.act({ $0.windUpCompany(companyID: a.companyID, keepingMachines: keepMachines) }) == true else { return false }
        if a.alone { store.act { $0.recordPushedThrough(companyID: a.companyID) } }
        return true
    }

    private func finish(_ a: CloseAsk, _ ok: Bool) {
        ask = nil
        if !ok {
            store.show("\(a.name) could not be closed.", tone: "warn")
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            store.show("\(a.name) is closed down, its things sold and its debts paid." + (a.alone ? " The other owners did not want this." : ""), tone: "n")
            Self.leaveClosedCompany(store, keepMachines: keepMachines)
        }
    }

    static func leaveClosedCompany(_ store: GameStore, keepMachines: Bool) {
        store.popToRoot(store.tab)
        if keepMachines { store.push(.cityLife(.closingSale)) }
    }
}

struct CompanyCloseSheet: View {
    var ask: CloseAsk
    var commit: () -> Bool
    var finish: (Bool) -> Void
    var cancel: () -> Void
    @State private var sealed = false

    private var staffLine: String {
        ask.staff == 1 ? "1 person loses their job; the assets are sold" : "\(ask.staff) people lose their jobs; the assets are sold"
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            ZStack {
                top
                if sealed {
                    MBSeal(text: "Closed", tone: .gold, feel: nil, cue: nil)
                        .transition(.scale(scale: 1.4).combined(with: .opacity))
                }
            }
            .frame(height: 64)
            Text("Close \(ask.name) for good?")
                .mbText(.cardTitle)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            MBMoney(amount: ask.toOwner, currency: ask.currency, role: .bigFigure, kind: .amount)
            Text("you receive about").mbText(.caption, color: MB.inkSoft)
            Text(staffLine).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if ask.fromAccount > 0 {
                Text("Its debts take \(ask.currency.amount(ask.fromAccount)) from your account.")
                    .mbText(.caption, color: MB.loss)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, MB.Space.s)
        .mbSheetFooter {
            MBConfirmButton(title: "Close", doneTitle: "Closed",
                         tone: .danger, identifier: "company-close-hold") { land() }
            Button("Cancel", role: .cancel) { cancel() }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .accessibilityIdentifier("confirm-cancel")
        }
    }

    private var top: some View {
        MBArt(TradeArt.hero(tradeID: ask.tradeID, premisesKind: nil, squareMetres: 0, companyID: ask.companyID))
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
    }

    private func land() {
        guard !sealed else { return }
        guard commit() else {
            MBHaptics.play(.refuse)
            finish(false)
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(MBMotion.enter) { sealed = true }
            MBHaptics.play(.sealThud)
            try? await Task.sleep(for: .milliseconds(900))
            finish(true)
        }
    }
}
