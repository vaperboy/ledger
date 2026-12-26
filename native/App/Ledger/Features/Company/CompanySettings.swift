import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

extension ClosureQuote: ScreenSummary {}

@MainActor enum CompanySettings {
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

struct CompanyPapersList: View {
    var engine: GameEngine
    var company: Company

    var body: some View {
        let lic: [FinanceLine] = engine.financeOverview(companyID: company.id).licences
        let cur: Currency = engine.currency(for: company)
        if !lic.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Documents and permits").mbText(.cardTitle, color: MB.ink)
                MBRowStack(inset: 0) {
                    ForEach(lic) { (l: FinanceLine) in
                        let held: Bool = l.label.hasSuffix(" \u{2713}")
                        MBRow(title: held ? String(l.label.dropLast(2)) : l.label, subtitle: l.detail.isEmpty ? nil : l.detail, trailing: {
                            Text(held ? "Held" : l.amount > 0 ? cur.compact(l.amount) : "free").mbText(.rowFigure, color: held ? MB.gain : MB.ink)
                        })
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("company-documents")
        }
    }
}

struct CompanyOwnersPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var page: OwnerPage?

    var body: some View {
        MBTaskPage(title: "Sell or close", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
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
        .accessibilityIdentifier("owners-board")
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
        .accessibilityIdentifier("owners-dividends")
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
                    .accessibilityIdentifier("company-pause-go")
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

struct CompanyRunningPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        MBTaskPage(title: "Still running", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID) {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    ContractRowsCard(source: .business(co.id))
                    if JointVenturePartnersCard.applies(co, e) {
                        if store.levelOpen(.jointVentures) { JointVenturePartnersCard(engine: e, company: co) } else { LevelLockCard(feature: .jointVentures) }
                    }
                    if CompanySoftwareSection.applies(co, e) { CompanySoftwareRow(engine: e, company: co).id(co.id) }
                    if FarmFactory.handles(co.type) { CompanyProductionCard(companyID: co.id) }
                }
            }
        }
        .modifier(CompanyColours(companyID: companyID))
    }

    static func line(_ e: GameEngine, _ co: Company) -> String {
        var parts: [String] = []
        let contracts: Int = e.state.openContracts(ofBusiness: co.id).count
        if contracts > 0 { parts.append(contracts == 1 ? "1 contract" : "\(contracts) contracts") }
        if JointVenturePartnersCard.applies(co, e) { parts.append("partners") }
        if CompanySoftwareSection.applies(co, e) { parts.append("software") }
        if FarmFactory.handles(co.type) { parts.append("production") }
        guard let last = parts.last else { return "" }
        return parts.count == 1 ? last : parts.dropLast().joined(separator: ", ") + " and " + last
    }
}
