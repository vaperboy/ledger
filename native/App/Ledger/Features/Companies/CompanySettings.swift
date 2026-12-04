import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

struct CompanySettings: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var closeWeeks = 4
    @State private var giveUpRent = false
    @State private var pauseSubscriptions = false
    @State private var pending: PendingAction?

    var body: some View {
        let cur = engine.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            closing(cur)
            documents(cur)
            windUp(cur)
        }
        .mbConfirm($pending)
    }

    @ViewBuilder private func closing(_ cur: Currency) -> some View {
        if company.status == .closed {
            closedCard()
        } else if company.status == .open {
            closeCard(cur)
        }
    }

    private func closedCard() -> some View {
        let left = company.int("closeW")
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Closed").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(left > 0 && left < 999 ? "reopens in \(left.weeksText)" : "until you reopen").mbText(.caption, color: MB.caution)
            }
            Text("No sales; rent continues, wages drop to 40% after two weeks.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Open again") { reopen() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("settings-closed")
    }

    private func reopen() {
        switch store.act({ $0.reopenCompany(companyID: company.id) }) {
        case .ok?:
            MBHaptics.play(.outcomeGood)
            store.show("\(company.name) is open again.", tone: "good")
        case nil: break
        default:
            MBHaptics.play(.refuse)
            store.show("It is not closed.", tone: "warn")
        }
    }

    private func closeCard(_ cur: Currency) -> some View {
        let notice = engine.closeNoticeTerms(companyID: company.id)
        let hasPlans = company.value("eq").object.values.contains(where: { !$0["sub"].isNull })
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Close for a while").mbText(.cardTitle, color: MB.ink)
            Text("Reopens by itself; rent continues, wages drop to 40% after two weeks.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBSegmented(selection: $closeWeeks, items: [2, 4, 8, 13, 26], title: { (w: Int) -> String in "\(w) weeks" }, style: .tabs, label: "Weeks closed")
            if let notice {
                MBRow(title: "Give up the rent",
                      subtitle: "Three months' rent as notice (\(cur.short(notice.notice)))" + (notice.depositBack > 0 ? ", deposit of \(cur.short(notice.depositBack)) back" : "") + ". You will need new premises to reopen.",
                      trailing: { MBSwitch(isOn: $giveUpRent, label: "Give up the rent") })
            }
            if hasPlans {
                MBRow(title: "Pause subscriptions",
                      subtitle: "No charge while it is closed; the plans start again when it reopens. Your data is kept.",
                      trailing: { MBSwitch(isOn: $pauseSubscriptions, label: "Pause subscriptions") })
            }
            Button("Close for \(closeWeeks) weeks") { confirmClose(notice, cur) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("settings-close")
    }

    private func confirmClose(_ notice: (notice: Double, depositBack: Double)?, _ cur: Currency) {
        let weeks = closeWeeks, giveUp = giveUpRent && notice != nil
        let message = "No sales until it reopens; customers drift away the longer it is shut." + (giveUp ? " The lease ends now: \(cur.display(notice?.notice ?? 0)) notice." : "")
        pending = PendingAction(title: "Close \(company.name) for \(weeks) weeks?", message: message, button: "Close for \(weeks) weeks", destructive: true) {
            switch store.act({ $0.closeCompany(companyID: company.id, weeks: weeks, giveUpRent: giveUp, pauseSubscriptions: pauseSubscriptions) }) {
            case .ok?:
                giveUpRent = false
                store.show("\(company.name) is closed for \(weeks) weeks.", tone: "n")
            case .notOpen?:
                MBHaptics.play(.refuse)
                store.show("Only an open company can be closed.", tone: "warn")
            case nil: break
            default:
                MBHaptics.play(.refuse)
                store.show("It cannot be closed now.", tone: "warn")
            }
        }
    }

    @ViewBuilder private func windUp(_ cur: Currency) -> some View {
        if company.status.isLive && engine.isBranch(companyID: company.id) {
            branchExit(cur)
        } else if company.status.isLive {
            CompanyCloseForGood(engine: engine, company: company)
        }
    }

    @ViewBuilder private func branchExit(_ cur: Currency) -> some View {
        let plan = engine.branchClosurePlan(storeID: company.id), quote = engine.branchSaleQuote(storeID: company.id)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Close or sell this branch").mbText(.cardTitle, color: MB.ink)
            Text("Close the branch or sell it with its site and staff; the money stays in the chain.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBRowStack {
                if let p = plan {
                    MBRow(title: "Closing: cash in less costs", trailing: { MBMoney(amount: p.net, currency: cur, role: .rowFigure, kind: .change) })
                    MBRow(title: "Move to other branches / redundant", trailing: { Text("\(p.transfers.count) / \(p.redundancies)").mbText(.rowFigure, color: MB.ink) })
                }
                if let q = quote {
                    MBRow(title: "A buyer pays", trailing: { MBMoney(amount: q.price, currency: cur, role: .rowFigure, kind: .change) })
                }
            }
            if let p = plan {
                Button("Close \(company.name)") { confirmBranch(close: true, amount: p.net, cur) }
                    .buttonStyle(MBQuietButtonStyle())
            }
            if let q = quote {
                Button("Sell \(company.name) as a going concern") { confirmBranch(close: false, amount: q.price, cur) }
                    .buttonStyle(MBQuietButtonStyle())
            }
            if plan == nil && quote == nil {
                Text("This branch cannot leave the chain now.").mbText(.caption, color: MB.inkFaint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("settings-branch")
    }

    private func confirmBranch(close: Bool, amount: Double, _ cur: Currency) {
        let name = company.name, id = company.id
        pending = PendingAction(title: close ? "Close \(name)?" : "Sell \(name)?",
                                message: close ? "This is final. The branch is wound down into the chain (\(cur.display(amount)) net)." : "This is final. The buyer takes the site and the staff and pays the chain \(cur.display(amount)).",
                                button: close ? "Close the branch" : "Sell the branch", destructive: true) {
            let ok: Bool
            if close {
                switch store.act({ $0.closeBranch(storeID: id) }) {
                case .success?: ok = true
                case .failure(.votedDown(let pct))?:
                    MBHaptics.play(.refuse)
                    store.outcome(chosen: "Close the branch", result: "The co-owners voted it down: \(pct)% of the shares were for it. \(name) stays open.")
                    return
                default: ok = false
                }
            } else {
                if case .success = store.act({ $0.sellBranch(storeID: id) }) { ok = true } else { ok = false }
            }
            MBHaptics.play(ok ? .sealThud : .refuse)
            store.show(ok ? (close ? "\(name) is closed." : "\(name) is sold.") : "\(name) could not leave the chain.", tone: ok ? "n" : "warn")
        }
    }

    @ViewBuilder private func documents(_ cur: Currency) -> some View {
        let lic = engine.financeOverview(companyID: company.id).licences
        if !lic.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Documents and permits").mbText(.cardTitle, color: MB.ink)
                MBRowStack {
                    ForEach(lic) { (l: FinanceLine) in
                        MBRow(title: l.label, subtitle: l.detail.isEmpty ? nil : l.detail, trailing: { Text(l.amount > 0 ? cur.short(l.amount) : "free").mbText(.rowFigure, color: MB.ink) })
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("settings-documents")
        }
    }
}
