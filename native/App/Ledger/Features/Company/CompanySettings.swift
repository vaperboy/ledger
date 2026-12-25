import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

enum CompanySettingsPage: String, Identifiable, Hashable {
    case documents, name, owners, manager, closing, sale, closeForGood, companies, running
    var id: String { rawValue }
}

struct CompanySettingsSummary: ScreenSummary {
    struct Manager: Equatable, Sendable {
        var name: String?
        var authority: Authority?
    }

    var name: String
    var papersHeld: Int
    var papersTotal: Int
    var ownership: Double
    var manager: Manager?
    var isOpen: Bool
    var isClosed: Bool
    var isLive: Bool
    var closedWeeksLeft: Int
    var saleValue: Double?
    var closedByAuthorities: Bool = false

    var papersLine: String { papersTotal == 0 ? "None needed" : papersHeld >= papersTotal ? "All in order" : "\(papersHeld) of \(papersTotal) held" }
    var closedLine: String { closedWeeksLeft > 0 && closedWeeksLeft < 999 ? "Reopens in \(closedWeeksLeft.weeksText)" : "Until you reopen" }

    static func make(_ e: GameEngine, companyID: Int) -> CompanySettingsSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let licences: LicenceCount = e.licenceCount(companyID: companyID)
        var papersHeld: Int = licences.held
        var papersTotal: Int = licences.total
        if papersTotal == 0 {
            let documents: [FinanceLine] = e.financeOverview(companyID: companyID).licences
            papersTotal = documents.count
            papersHeld = documents.filter { (l: FinanceLine) -> Bool in l.label.hasSuffix(" \u{2713}") }.count
        }
        var manager: Manager?
        if CompanyManagement.showsRoster(co) {
            manager = Manager(name: co.managerID.flatMap { (id: Int) -> String? in e.state.people[id]?.name }, authority: e.managerDesk(companyID: companyID)?.authority)
        }
        return CompanySettingsSummary(name: co.name, papersHeld: papersHeld, papersTotal: papersTotal, ownership: co.ownership, manager: manager,
                                      isOpen: co.status == .open, isClosed: co.status == .closed, isLive: co.status.isLive,
                                      closedWeeksLeft: co.int("closeW"), saleValue: SaleSummary.make(e, companyID: companyID)?.value,
                                      closedByAuthorities: co.closedReason == .authorities)
    }
}

extension ClosureQuote: ScreenSummary {}

struct CompanySettings: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var open: (CompanySettingsPage) -> Void

    private var summary: CompanySettingsSummary? {
        let id: Int = company.id
        return (store.summary("settings.\(id)") { (e: GameEngine) -> CompanySettingsSummary? in CompanySettingsSummary.make(e, companyID: id) }) ?? nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let s = summary { rows(s) }
        }
    }

    private func rows(_ s: CompanySettingsSummary) -> some View {
        VStack(spacing: 0) {
            if s.isLive || s.isClosed {
                MBPageRow(icon: .edit, title: "Look", detail: "Logo, banner and building", id: "settings-look") { store.push(.wardrobeBusiness(company.id)) }
            }
            if s.isLive {
                MBPageRow(icon: .tag, title: "Name", detail: s.name, id: "settings-name") { open(.name) }
            }
            MBPageRow(icon: .document, title: "Papers and licences", detail: s.papersLine, id: "settings-papers") { open(.documents) }
            if s.isLive {
                MBPageRow(icon: .team, title: "Owners and dividends", detail: "You own \(Figures.percentPoints(s.ownership, decimals: 0))", id: "settings-owners") { open(.owners) }
                if let manager = s.manager { managerRow(manager) }
            }
            if s.isOpen {
                MBPageRow(icon: .hourglass, title: "Close for a while", detail: "Reopens by itself", id: "settings-close") { open(.closing) }
            }
            if s.isClosed { closedRow(s) }
            if let value = s.saleValue {
                MBPageRow(icon: .exchange, title: "Sell the company", detail: "Worth about " + store.compact(value, in: company), id: "settings-sell") { open(.sale) }
            }
            if s.isLive {
                MBPageRow(icon: .close, title: "Close for good", detail: "Get back what is left", id: "settings-wind-up") { open(.closeForGood) }
            }
            if s.isClosed && !CompanyRunningPage.line(engine, company).isEmpty {
                MBPageRow(icon: .document, title: "Still running", detail: CompanyRunningPage.line(engine, company), id: "settings-running") { open(.running) }
            }
        }
    }

    @ViewBuilder private func managerRow(_ manager: CompanySettingsSummary.Manager) -> some View {
        if let authority = manager.authority, let name = manager.name {
            let first: String = name.split(separator: " ").first.map(String.init) ?? "the manager"
            VStack(spacing: 0) {
                MBHairline()
                HStack(spacing: MB.Space.m) {
                    Button { MBHaptics.play(.select); open(.manager) } label: {
                        HStack(spacing: MB.Space.m) {
                            MBIconView(.settings, size: MB.Icon.m, color: MB.brass).frame(width: MB.Icon.m + MB.Space.s)
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text("Let \(first) decide").mbText(.name, color: MB.ink)
                                Text("Orders, repairs, hiring").mbText(.caption, color: MB.inkSoft)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: MB.Space.s)
                        }
                        .padding(.vertical, MB.Space.s)
                        .frame(minHeight: MB.Space.touch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("settings-manager-decides")
                    MBSwitch(isOn: Binding(get: { authority.actsAlone }, set: { (on: Bool) in decide(on) }), label: "Let \(first) decide")
                }
            }
        } else {
            MBPageRow(icon: .team, title: "Manager", detail: "No manager yet", id: "settings-manager") { open(.manager) }
        }
    }

    private func decide(_ on: Bool) {
        let id: Int = company.id
        store.act { $0.setManagerAuthority(companyID: id, authority: on ? .withinBudget : .asksFirst) }
    }

    @ViewBuilder private func closedRow(_ s: CompanySettingsSummary) -> some View {
        HStack(spacing: MB.Space.m) {
            MBRow(title: "Closed", subtitle: s.closedLine, leading: { MBIconView(.hourglass, size: MB.Icon.m, color: MB.caution) }, trailing: { EmptyView() })
            if !s.closedByAuthorities {
                Button("Open again") { Self.reopen(store, company) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-closed")
    }

    static func reopen(_ store: GameStore, _ company: Company) {
        switch store.act({ $0.reopenCompany(companyID: company.id) }) {
        case .ok?:
            MBHaptics.play(.outcomeGood)
            store.show("\(company.name) is open again.", tone: "good")
        case .restricted(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil: break
        default:
            MBHaptics.play(.refuse)
            store.show("It is not closed.", tone: "warn")
        }
    }
}

struct CompanyPageHero: View {
    var engine: GameEngine
    var company: Company
    var dimmed = false

    var body: some View {
        CompanyTradeScene(tradeID: company.type, fallback: TradeArt.hero(tradeID: company.type, premisesKind: engine.tradeInfo(companyID: company.id)?.premisesKind,
                                                                         squareMetres: engine.state.premises(ofBusiness: company.id).squareMetres, companyID: company.id))
            .saturation(dimmed ? 0.35 : 1)
    }
}

struct CompanyFigureBand: View {
    struct Item: Identifiable {
        var id: String { label }
        var value: String
        var label: String
    }

    var items: [Item]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { cells }
            VStack(alignment: .leading, spacing: MB.Space.m) { cells }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private var cells: some View {
        ForEach(items) { (item: Item) in
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(item.value).mbText(.rowFigure, color: MB.ink).monospacedDigit().lineLimit(1)
                Text(item.label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

struct CompanyDocumentsPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        MBTaskPage(title: "Papers and licences", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID) {
                VStack(alignment: .leading, spacing: MB.Space.gutter) {
                    documents(e, co)
                    if !e.licences(companyID: co.id).isEmpty { CompanyLicences(engine: e, company: co) }
                }
            }
        }
        .modifier(CompanyColours(companyID: companyID))
    }

    @ViewBuilder private func documents(_ e: GameEngine, _ co: Company) -> some View {
        let lic: [FinanceLine] = e.financeOverview(companyID: co.id).licences
        let cur: Currency = e.currency(for: co)
        if !lic.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Documents and permits").mbText(.cardTitle, color: MB.ink)
                MBRowStack(inset: 0) {
                    ForEach(lic) { (l: FinanceLine) in
                        MBRow(title: l.label, subtitle: l.detail.isEmpty ? nil : l.detail, trailing: { Text(l.amount > 0 ? cur.compact(l.amount) : "free").mbText(.rowFigure, color: MB.ink) })
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("settings-documents")
        }
    }
}

struct CompanyOwnersPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var page: OwnerPage?

    var body: some View {
        MBTaskPage(title: "Owners and dividends", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID) {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    CompanyOwnershipSection(engine: e, company: co) { (p: OwnerPage) in page = p }
                    if e.isListed(companyID: co.id) || co.ownership < 99.99 { dividends(e, co) }
                    if co.ownership < 99.99 { board(co) }
                }
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .navigationDestination(item: $page) { (p: OwnerPage) in OwnerPageView(page: p).environment(store) }
    }

    private func board(_ co: Company) -> some View {
        Button {
            MBHaptics.play(.tick)
            store.openGroupEntity(companyID: co.id, section: "boardroom")
        } label: {
            MBRow(title: "Board meetings", chevron: true, leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("settings-board")
    }

    private func dividends(_ e: GameEngine, _ co: Company) -> some View {
        let policy: String = e.dividendPolicy(companyID: co.id)
        return Button {
            MBHaptics.play(.tick)
            page = .pay(co.id)
        } label: {
            MBRow(title: "Dividends", subtitle: Shareholders.policyNames[policy] ?? policy, chevron: true, leading: { MBIconView(.coin, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("settings-dividends")
    }
}

struct CompanyClosingPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    @State private var closeWeeks = 4
    @State private var giveUpRent = false
    @State private var pending: PendingAction?

    private static let choices: [Int] = [2, 4, 8, 13, 26]

    var body: some View {
        MBTaskPage(title: "Close for a while", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID), co.status == .open {
                content(e, co)
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .mbConfirm($pending)
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let notice = e.closeNoticeTerms(companyID: co.id)
        let weeks: Int = closeWeeks
        let leaving: Bool = giveUpRent && notice != nil
        let id: Int = co.id
        let quote: ClosureQuote? = (store.summary("closing.\(id).\(weeks).\(leaving)") { (engine: GameEngine) -> ClosureQuote? in
            engine.closureQuote(companyID: id, weeks: weeks, giveUpRent: leaving)
        }) ?? nil
        let back: String = GameCalendar.dateString(week: e.state.week + weeks)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            CompanyPageHero(engine: e, company: co, dimmed: true)
            Text("Closed for \(weeks.weeksText)").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            MBSegmented(selection: $closeWeeks, items: Self.choices, title: { (w: Int) -> String in w == 26 ? "26 weeks" : "\(w)" }, style: .tabs, label: "Weeks closed")
            MBRowStack {
                if let quote {
                    if quote.rent > 0.5 { effect(.home, "Rent goes on", "\u{2212}" + cur.amount(quote.rent)) }
                    if quote.wages > 0.5 {
                        effect(.team, weeks > 2 ? "Pay drops to 40% after 2 weeks" : "Pay stays full for 2 weeks", "\u{2212}" + cur.amount(quote.wages))
                    }
                    if quote.other > 0.5 { effect(.coin, "Other running costs", "\u{2212}" + cur.amount(quote.other)) }
                }
                if let quote, quote.regularsLost >= 0.005 { effect(.star, "Regulars forget you a little", "\u{2212}" + Figures.percent(quote.regularsLost, decimals: 0)) }
                effect(.store, "No sales until it reopens", "")
                if let notice {
                    MBRow(title: "Give up the rent",
                          subtitle: "Three months' rent as notice (\(cur.amount(notice.notice)))" + (notice.depositBack > 0 ? ", deposit of \(cur.amount(notice.depositBack)) back" : "") + ". You will need new premises to reopen.",
                          leading: { MBIconView(.exchange, size: MB.Icon.m, color: MB.brass) },
                          trailing: { MBSwitch(isOn: $giveUpRent, label: "Give up the rent") })
                }
            }
            Text("It opens again by itself around \(back).").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .mbSheetFooter {
            HStack(spacing: MB.Space.m) {
                Button("Keep it open") { dismiss() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                Button("Close for \(weeks) weeks") { confirmClose(co, notice, cur) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("settings-close-go")
            }
        }
    }

    private func effect(_ icon: MBIcon, _ title: String, _ value: String) -> some View {
        MBRow(title: title, leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) }, trailing: { Text(value).mbText(.rowFigure, color: MB.ink).monospacedDigit() })
    }

    private func confirmClose(_ company: Company, _ notice: (notice: Double, depositBack: Double)?, _ cur: Currency) {
        let weeks = closeWeeks, giveUp = giveUpRent && notice != nil
        let drifts: Bool = (store.engine?.closureQuote(companyID: company.id, weeks: weeks, giveUpRent: giveUp)?.regularsLost ?? 0) > 0
        let message = "No sales until it reopens" + (drifts ? "; customers drift away the longer it is shut." : ".") + (giveUp ? " The lease ends now: \(cur.amount(notice?.notice ?? 0)) notice." : "")
        pending = PendingAction(title: "Close \(company.name) for \(weeks) weeks?", message: message, button: "Close for \(weeks) weeks", destructive: true) {
            switch store.act({ $0.closeCompany(companyID: company.id, weeks: weeks, giveUpRent: giveUp) }) {
            case .ok?:
                giveUpRent = false
                store.show("\(company.name) is closed for \(weeks) weeks.", tone: "n")
                dismiss()
            case .notOpen?:
                MBHaptics.play(.refuse)
                store.show("Only an open company can be closed.", tone: "warn")
            case .restricted(let why)?:
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
            case nil: break
            default:
                MBHaptics.play(.refuse)
                store.show("It cannot be closed now.", tone: "warn")
            }
        }
    }
}
