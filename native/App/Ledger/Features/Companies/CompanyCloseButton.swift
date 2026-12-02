import Countries
import SwiftUI
import GameCore
import Finance
import Businesses
import Simulation

struct HoldButton: View {
    var title: String
    var seconds: Double
    var tint: Color
    var identifier: String
    var onDone: () -> Void

    var body: some View {
        MBHoldButton(title: title, doneTitle: "Done", tone: .danger, duration: seconds, identifier: identifier, action: onDone)
    }
}

struct CloseAsk: Identifiable {
    let id = UUID()
    var companyID: Int
    var name: String
    var tradeID: String
    var staff: Int
    var currency: Currency
    var refusal: String?
    var toOwner: Double
    var fromAccount: Double
    var alone: Bool
}

struct CompanyCloseButton: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var ask: CloseAsk?

    var body: some View {
        Group {
            if company.status.isLive && !engine.isBranch(companyID: company.id) {
                Button { open() } label: {
                    Text("Close company").mbText(.button, color: MB.loss).frame(maxWidth: .infinity)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("company-close")
            }
        }
        .mbSheet(item: $ask, title: { _ in "" }, detent: .fit) { (a: CloseAsk) in
            CompanyCloseSheet(ask: a, commit: { commit(a) }, finish: { (ok: Bool) in finish(a, ok) }, cancel: { ask = nil })
        }
    }

    private func open() {
        let id: Int = company.id
        let terms: GameEngine.WindUpTerms? = engine.windUpTerms(companyID: id)
        ask = CloseAsk(companyID: id, name: company.name, tradeID: company.type, staff: company.staff.count, currency: engine.currency(for: company),
                       refusal: terms?.refusal, toOwner: terms?.toOwner ?? 0, fromAccount: terms?.fromAccount ?? 0,
                       alone: engine.boardVote(kind: "close", companyID: id).pushedThroughAlone)
    }

    private func commit(_ a: CloseAsk) -> Bool {
        if a.refusal != nil { return store.act({ $0.fileForBankruptcy(companyID: a.companyID) }) == true }
        guard store.act({ $0.windUpCompany(companyID: a.companyID) }) == true else { return false }
        if a.alone { store.act { $0.recordPushedThrough(companyID: a.companyID) } }
        return true
    }

    private func finish(_ a: CloseAsk, _ ok: Bool) {
        ask = nil
        if !ok {
            store.show("\(a.name) could not be closed.", tone: "warn")
            return
        }
        guard a.refusal == nil else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            store.show("\(a.name) is closed down, its things sold and its debts paid." + (a.alone ? " The other owners did not want this." : ""), tone: "n")
        }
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
                    MBSeal(text: ask.refusal == nil ? "Closed" : "Bankrupt", tone: ask.refusal == nil ? .gold : .alarm, feel: nil, cue: nil)
                        .transition(.scale(scale: 1.4).combined(with: .opacity))
                }
            }
            .frame(height: 64)
            Text(ask.refusal == nil ? "Close \(ask.name) for good?" : "It cannot be closed")
                .mbText(.cardTitle)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let refusal = ask.refusal {
                Text(refusal).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            } else {
                MBMoney(amount: ask.toOwner, currency: ask.currency, role: .bigFigure, kind: .amount)
                Text("you receive about").mbText(.caption, color: MB.inkSoft)
                Text(staffLine).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if ask.fromAccount > 0 {
                    Text("Its debts take \(ask.currency.tidyDisplay(ask.fromAccount)) from your account.")
                        .mbText(.caption, color: MB.loss)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, MB.Space.s)
        .mbSheetFooter {
            MBHoldButton(title: ask.refusal == nil ? "Hold to close" : "Hold to file for bankruptcy", doneTitle: ask.refusal == nil ? "Closed" : "Filed",
                         tone: .danger, duration: 2.0, identifier: "company-close-hold") { land() }
            Button("Cancel", role: .cancel) { cancel() }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .accessibilityIdentifier("confirm-cancel")
        }
    }

    @ViewBuilder private var top: some View {
        if ask.refusal == nil {
            MBArt(TradeArt.hero(tradeID: ask.tradeID, premisesKind: nil, squareMetres: 0, companyID: ask.companyID))
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
        } else {
            MBIconView(.warning, size: 28, color: MB.caution)
                .frame(width: 64, height: 64)
                .mbWell(radius: 32)
        }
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
