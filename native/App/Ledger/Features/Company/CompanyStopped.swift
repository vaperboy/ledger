import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum CompanyStoppedWords {
    static func incident(_ id: String) -> String {
        switch id {
        case "g_fire": return "the fire"
        case "v_poison": return "the food poisoning"
        case "v_licence": return "the licence trouble"
        case "p_accident": return "the accident"
        default: return "what happened"
        }
    }

    static func shortDate(week: Int) -> String {
        GameCalendar.dateString(week: week).split(separator: " ").prefix(2).joined(separator: " ")
    }

    static func staffPay(_ co: Company) -> (value: String, label: String) {
        let left: Int = co.int(CompanyKey.closedWeeksLeft)
        let gone: Int = co.int("closeTot", left) - left
        return ("40% pay", gone < 2 ? "staff, from week 3" : "staff, from now")
    }
}

struct CompanyStatePill: View {
    @Environment(GameStore.self) private var store
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let pill = Self.pill(co) ?? Self.unstaffed(co, staff: e.state.staff(of: co).count) ?? Self.new(co, week: e.state.week) {
            MBStatusPill(text: pill.text, state: pill.state)
                .background(Capsule().fill(MB.ground.opacity(0.72)))
                .accessibilityIdentifier("company-state")
        }
    }

    static func unstaffed(_ co: Company, staff: Int) -> (text: String, state: MBStatusPill.State)? {
        co.status == .open && staff == 0 && co.managerID == nil && CompanyManagement.showsRoster(co) ? ("No staff yet", .tight) : nil
    }

    static func new(_ co: Company, week: Int) -> (text: String, state: MBStatusPill.State)? {
        co.status == .open && week - co.foundedWeek < 2 ? ("New", .live) : nil
    }

    static func pill(_ co: Company) -> (text: String, state: MBStatusPill.State)? {
        if co.isHeldForSale { return nil }
        switch co.status {
        case .closed: return ("Closed", .tight)
        case .bust: return ("Shut down", .bad)
        case .sold: return co.end?.kind == .closed ? ("Closed", .closed) : ("Sold", .closed)
        case .open, .setup: return nil
        }
    }
}

struct CompanyStoppedToday: View {
    @Environment(GameStore.self) private var store
    var engine: GameEngine
    var company: Company
    var others: Int
    var openManage: () -> Void
    @State private var record = false
    @State private var running = false

    private var cur: Currency { engine.currency(for: company) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if company.isHeldForSale {
                held
            } else {
                switch company.status {
                case .closed: closed
                case .bust: shutDown
                case .sold:
                    if company.end?.kind == .closed { closedForGood } else { sold }
                case .open, .setup: EmptyView()
                }
            }
        }
        .navigationDestination(isPresented: $record) { CompanyRecordPage().environment(store) }
        .navigationDestination(isPresented: $running) { CompanyRunningPage(companyID: company.id).environment(store) }
    }

    @ViewBuilder private var held: some View {
        CompanyHeadline(text: "It is waiting for a buyer.", line: "The marketplace is holding it.")
        card { EmptyView() }
        seeCompanies
    }

    @ViewBuilder private var sold: some View {
        let end: CompanyEnd? = company.end
        CompanyHeadline(text: soldTitle(end), line: soldLine(end))
        if let end { CompanyFacts(facts: history(end, verb: "you sold it")) }
        card {
            if let end, !end.buyer.isEmpty, end.buyer != "Dissolution", end.kind == .sold {
                HStack(spacing: MB.Space.m) {
                    OwnerFace(name: end.buyer, isYou: false)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(end.buyer.prefix(1).uppercased() + end.buyer.dropFirst()).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        Text("Owns it now").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                }
                .padding(.vertical, MB.Space.m)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("company-buyer")
            }
        }
        seeCompanies
    }

    private func soldLine(_ end: CompanyEnd?) -> String {
        guard let end else { return "" }
        guard end.kind == .sold, !end.buyer.isEmpty, end.buyer != "Dissolution" else { return "It is no longer yours." }
        return "It is no longer yours. The \(engine.tradeName(company).lowercased()) is still open."
    }

    private func soldTitle(_ end: CompanyEnd?) -> String {
        guard let end else { return "It is no longer yours." }
        if end.kind == .seizedByBank { return "The bank sold it." }
        if end.buyer == "Dissolution" { return "The partnership ended." }
        guard let price = end.price else { return "You sold it." }
        return "You sold it for \(cur.amount(price))."
    }

    private func history(_ end: CompanyEnd, verb: String) -> [CompanyFact] {
        var out: [CompanyFact] = [CompanyFact(value: CompanyStoppedWords.shortDate(week: end.week), label: verb),
                                  CompanyFact(value: end.weeksOwned.weeksText, label: "it was yours")]
        if let earned = end.earned {
            out.append(CompanyFact(value: (earned < 0 ? "\u{2212}" : "+") + cur.amount(abs(earned)), label: "it earned you", tone: earned < 0 ? MB.loss : MB.gain))
        }
        return out
    }

    @ViewBuilder private var closedForGood: some View {
        CompanyHeadline(text: "You closed it for good.", line: "It cannot open again.")
        if let end = company.end {
            CompanyFacts(facts: history(end, verb: "you closed it"))
            if let bill = end.bill { lastBill(bill) }
        }
        if let auction = engine.closingAuction(companyID: company.id), !auction.settled {
            CompanyRowLink(title: "Closing sale", detail: "Ends in \(RealTimeWords.wait(auction.secondsLeft(at: Date().timeIntervalSince1970)))", id: "company-closing-sale", leading: {
                CompanySlot { MBIconView(.hourglass, size: MB.Icon.s, color: MB.brass) }
            }, action: { store.push(.cityLife(.closingSale)) })
        }
        seeCompanies
    }

    private func lastBill(_ bill: CompanyEnd.Bill) -> some View {
        let paying: Bool = bill.fromAccount > 0
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("The last bill").mbText(.name)
            MBHairline()
            billLine("Its things, sold so far", cur.amount(bill.things))
            billLine("Its bills, paid", bill.bills > 0.5 ? "\u{2212}" + cur.amount(bill.bills) : "none")
            billLine("Loans", bill.loans > 0.5 ? "\u{2212}" + cur.amount(bill.loans) : "none")
            if bill.others > 0.5 { billLine("Other owners' share", "\u{2212}" + cur.amount(bill.others)) }
            MBHairline()
            billLine(paying ? "You paid" : "Paid to you", cur.amount(paying ? bill.fromAccount : bill.paid), paying ? MB.loss : MB.gain)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbPaperInk()
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MB.paper))
        .accessibilityIdentifier("company-last-bill")
    }

    private func billLine(_ label: String, _ value: String, _ color: Color = MB.ink) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label).mbText(.body)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.rowFigure, color: color).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var shutDown: some View {
        let end: CompanyEnd? = company.end
        CompanyHeadline(text: end == nil ? "It was shut down." : "The authorities shut it down.",
                        line: end.map { (x: CompanyEnd) -> String in "An audit found \(x.found.lowercased()). You got nothing for it." } ?? "")
        if let end {
            CompanyFacts(facts: penalties(end))
        }
        card(plate: end == nil ? "" : "Closed by order of the authorities", alarm: true) {
            if let end {
                let office: String = end.officeBanWeeks.map { (n: Int) -> String in ". No public office for \(n.weeksText)" } ?? ""
                row(icon: .document, title: "Your record", detail: CompanyStoppedWords.shortDate(week: end.week) + office, id: "company-record") {
                    store.ensureWorld()
                    record = true
                }
            }
        }
        seeCompanies
    }

    private func penalties(_ end: CompanyEnd) -> [CompanyFact] {
        var out: [CompanyFact] = []
        if let fine = end.fine { out.append(CompanyFact(value: cur.amount(fine), label: "fines you paid")) }
        if let weeks = end.tradeBanWeeks { out.append(CompanyFact(value: weeks.weeksText, label: "no trading")) }
        if Banking.loanBanUntil(engine.state) != nil { out.append(CompanyFact(value: "2 years", label: "no new bank loans")) }
        return out
    }

    @ViewBuilder private var closed: some View {
        let why: ClosedReason = company.closedReason
        let left: Int = company.int(CompanyKey.closedWeeksLeft)
        let date: String = GameCalendar.dateString(week: engine.state.week + left)
        let rent: Double? = PremisesLease.lease(engine.state, businessID: company.id)?.monthlyRent
        let team: Int = engine.state.staff(of: company).count
        switch why {
        case .nobodyWorks:
            CompanyHeadline(text: "Closed. Nobody works here.", line: "It opens as soon as you hire one person.")
        case .authorities:
            CompanyHeadline(text: "The authorities closed it until \(date).", line: "It opens by itself that day.")
        case .incident(let id):
            CompanyHeadline(text: "Closed after \(CompanyStoppedWords.incident(id)) until \(date).", line: "It opens by itself. Nothing is sold until then.")
        case .owner:
            CompanyHeadline(text: left >= 999 ? "Closed until you open it." : "Closed until \(date).",
                            line: left >= 999 ? "Nothing is sold until then." : "It opens by itself. Nothing is sold until then.")
        }
        CompanyFacts(facts: closedFacts(why, left: left, rent: rent, team: team))
        if why == .nobodyWorks {
            emptyRoom
        } else {
            let line: String = CompanyRunningPage.line(engine, company)
            card(plate: "Closed") {
                if !line.isEmpty { row(icon: .document, title: "Still running", detail: line.prefix(1).uppercased() + line.dropFirst(), id: "company-running") { running = true } }
            }
        }
        if others > 0 {
            CompanyRowLink(title: others == 1 ? "1 thing needs you" : "\(others) things need you", detail: "", id: "company-more-needs", leading: {
                CompanySlot { MBIconView(.inbox, size: MB.Icon.s, color: MB.caution) }
            }, action: openManage)
        }
        switch why {
        case .nobodyWorks:
            main("Hire someone", "company-hire") { store.push(.hire(company.id)) }
        case .owner, .incident:
            main("Open again", "company-open-again") { CompanySettings.reopen(store, company) }
        case .authorities:
            EmptyView()
        }
    }

    private func closedFacts(_ why: ClosedReason, left: Int, rent: Double?, team: Int) -> [CompanyFact] {
        var out: [CompanyFact] = []
        if why == .nobodyWorks {
            out.append(CompanyFact(value: team == 1 ? "1 person" : "\(team) people", label: "on the team"))
            out.append(CompanyFact(value: cur.amount(0), label: "sold while closed"))
        } else if left < 999 {
            out.append(CompanyFact(value: left.weeksText, label: "left"))
        }
        if let rent { out.append(CompanyFact(value: cur.amount(rent), label: "rent a month")) }
        if why != .nobodyWorks && team > 0 {
            let pay = CompanyStoppedWords.staffPay(company)
            out.append(CompanyFact(value: pay.value, label: pay.label))
        }
        return out
    }

    private var emptyRoom: some View {
        let face: CompanyFace = CompanyFace.of(engine, company)
        return VStack(spacing: 0) {
            CompanyBackdrop(backdropID: face.backdropID, tradeID: face.tradeID)
                .saturation(0.3)
                .overlay(MB.ground.opacity(0.5))
                .frame(height: 200)
                .clipped()
                .accessibilityHidden(true)
            row(icon: .hourglass, title: "Work there yourself", detail: "Your own hours open it too", id: "company-work-here") { workHere() }
                .padding(.horizontal, MB.Space.l)
        }
        .background(MBInk(MB.well))
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
    }

    private func workHere() {
        let id: Int = company.id
        store.act { $0.setWorksHere(companyID: id, works: true) }
        store.show("You work there now. It opens next week.", tone: "good")
    }

    private func card<Row: View>(plate: String = "", alarm: Bool = false, @ViewBuilder row: () -> Row) -> some View {
        VStack(spacing: 0) {
            CompanyPageHero(engine: engine, company: company, dimmed: true)
                .padding(.horizontal, MB.Space.page)
                .overlay {
                    if !plate.isEmpty {
                        Text(plate).mbText(.cardTitle, color: alarm ? MB.loss : MB.ink)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, MB.Space.l)
                            .padding(.vertical, MB.Space.s)
                            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.ground.opacity(0.86)))
                            .padding(MB.Space.l)
                    }
                }
            row().padding(.horizontal, MB.Space.l)
        }
        .background(MBInk(MB.well))
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
    }

    private func row(icon: MBIcon, title: String, detail: String, id: String, action: (() -> Void)?) -> some View {
        Button { MBHaptics.play(.select); action?() } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                if action != nil { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
            }
            .padding(.vertical, MB.Space.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .allowsHitTesting(action != nil)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private var seeCompanies: some View {
        main("See your companies", "company-see-companies") {
            if store.tab != .group { store.popToRoot(store.tab) }
            store.selectTab(.group, resetRoot: true)
        }
    }

    private func main(_ title: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button(title) { MBHaptics.play(.tick); action() }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier(id)
    }
}

struct CompanyRecordPage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let e = store.engine, let r = store.cachedWorldRead {
                RecordScreen(e: e, r: r, back: { dismiss() })
            } else {
                MBEmptyState.error(title: "The state's books did not open.", retry: { store.ensureWorld() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbScreen(title: "Your record")
            }
        }
        .task { store.ensureWorld() }
    }
}

struct CompanyClosedManage: View {
    @Environment(GameStore.self) private var store
    var engine: GameEngine
    var company: Company
    var open: (ManageTile.Target) -> Void
    @State private var reach = false

    var body: some View {
        let why: ClosedReason = company.closedReason
        let back: String = CompanyStoppedWords.shortDate(week: engine.state.week + company.int(CompanyKey.closedWeeksLeft))
        CompanyHeadline(text: "Nothing to do until it opens.")
        CompanyAlertCard(text: opens(why, back)) {
            switch why {
            case .nobodyWorks:
                Button("Hire") { MBHaptics.play(.tick); store.push(.hire(company.id)) }.buttonStyle(CompanyAlertButtonStyle())
            case .owner, .incident:
                Button("Open now") { MBHaptics.play(.tick); CompanySettings.reopen(store, company) }
                    .buttonStyle(CompanyAlertButtonStyle())
                    .accessibilityIdentifier("company-open-now")
            case .authorities:
                EmptyView()
            }
        }
        if company.managerID != nil { ManagerHomeRow(companyID: company.id).mbCard(lift: .flat) }
        CompanyManageGrid(tiles: tiles(why), open: open)
        MBMoreRow(icon: .bell, title: "Marketing", value: "No ads now", id: "company-reach") { reach = true }
            .navigationDestination(isPresented: $reach) { CompanyReachPage(companyID: company.id).environment(store) }
    }

    private func opens(_ why: ClosedReason, _ date: String) -> String {
        switch why {
        case .nobodyWorks: return "Opens when you hire someone"
        case .owner where company.int(CompanyKey.closedWeeksLeft) >= 999: return "Closed until you open it"
        case .owner, .incident, .authorities: return "Opens by itself \(date)"
        }
    }

    private func tiles(_ why: ClosedReason) -> [ManageTile] {
        let pay = CompanyStoppedWords.staffPay(company)
        return ManageTilesSummary.make(engine, companyID: company.id).tiles
            .filter { $0.id != "manage-marketing" }
            .map { (tile: ManageTile) -> ManageTile in
                var t: ManageTile = tile
                switch t.id {
                case "company-tab-team" where why != .nobodyWorks && !engine.state.staff(of: company).isEmpty:
                    t.state = pay.label == "staff, from now" ? "40% pay now" : "40% pay from week 3"
                    t.warning = false
                case "company-tab-sales":
                    t.state = "Not on sale now"
                    t.warning = false
                case "manage-suppliers", "manage-stock":
                    t.state = "No orders now"
                    t.warning = false
                default: break
                }
                return t
            }
    }
}

struct CompanyReachPage: View {
    @Environment(GameStore.self) private var store
    var companyID: Int

    var body: some View {
        MBTaskPage(title: "Marketing", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            MBRowStack(inset: 0) {
                MBMoreRow(icon: .bell, title: "Marketing", id: "company-reach-marketing") { store.openCompany(companyID, section: .marketing) }
            }
        }
        .modifier(CompanyColours(companyID: companyID))
    }
}
