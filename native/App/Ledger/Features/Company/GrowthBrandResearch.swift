import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct GroupBrandLine: View {
    var engine: GameEngine

    var body: some View {
        let b: BrandValue = engine.groupBrandValue()
        let parts: String = "Reputation: \(BrandWords.level(value: b.reputation, of: 40))\nYears trading: \(BrandWords.level(value: b.yearsTrading, of: 15))\nReach: \(BrandWords.level(value: b.reach, of: 25))\nAwards: \(BrandWords.level(value: b.awards, of: 20))"
        let help: String = "How well people know and trust the group's name. It lifts \(LaterFeatures.offers(.franchise) ? "sale offers and franchise fees" : "sale offers"), and grows with reputation, years trading, reach and awards.\n" + parts
        return HStack(spacing: MB.Space.s) {
            Text("Brand").mbText(.caption)
            Text(BrandWords.label(score: b.score)).mbText(.caption, color: MB.brass)
            MBInfoButton(title: "Brand", text: help)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 28)
    }
}

struct ResearchRow: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var open = false

    var body: some View {
        if !engine.showsMarketResearch(companyID: company.id) {
            EmptyView()
        } else if let lock = engine.unlockItem("research", companyID: company.id), !lock.unlocked {
            let why: String = lock.reason == LevelGates.lockLine(.research) ? LevelGates.explained(.research) : lock.reason
            Button { store.show(why, tone: "n") } label: {
                MBRow(title: "Research", subtitle: why, leading: { MBIconView(.lock, size: MB.Icon.m, color: MB.inkFaint) }, trailing: { Text("Locked").mbText(.caption, color: MB.inkFaint) })
            }.buttonStyle(MBPressStyle())
                .opacity(0.6)
        } else {
            openRow
        }
    }

    private var openRow: some View {
        let reports: Int = engine.research(companyID: company.id).count
        let waiting: Int = MarketResearch.pending(company).count
        let value: String = waiting > 0 ? "\(waiting) on its way" : (reports > 0 ? "\(reports) delivered" : "Buy a report")
        return Button { open = true } label: {
            MBRow(title: "Research", leading: { MBIconView(.stats, size: MB.Icon.m, color: MB.inkSoft) }, trailing: { Text(value).mbText(.caption, color: waiting > 0 ? MB.gain : MB.inkSoft) })
        }.buttonStyle(MBPressStyle())
            .companyGrowthPage(isPresented: $open, companyID: company.id, tab: .research)
    }
}

enum GrowthTab: String, CaseIterable, Hashable {
    case brand = "Brand", research = "Research"
}

private struct GrowthPagePresenter: ViewModifier {
    @Environment(GameStore.self) var store
    @Binding var isPresented: Bool
    var companyID: Int
    var tab: GrowthTab
    var customers: (() -> Void)?

    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .mbSheet(isPresented: $isPresented, title: "Growth", detent: .page) {
                    GrowthPage(companyID: companyID, tab: tab, close: { isPresented = false }, customers: customers)
                        .environment(store)
                }
                .modifier(CompanyColours(companyID: companyID))
        }
    }
}

extension View {
    func companyGrowthPage(isPresented: Binding<Bool>, companyID: Int, tab: GrowthTab = .brand, customers: (() -> Void)? = nil) -> some View {
        modifier(GrowthPagePresenter(isPresented: isPresented, companyID: companyID, tab: tab, customers: customers))
    }
}

struct KnownPlace: Equatable, Sendable, Identifiable {
    var id: Int
    var title: String
    var share: Double
    var settling: Bool
}

struct BrandSummary: ScreenSummary {
    var city: String
    var awareness: Double
    var brand: BrandValue
    var places: [KnownPlace]

    var headline: String {
        if awareness >= 55 { return "People here know you" }
        if awareness >= 12 { return "Some people know you" }
        return "Few people know you yet"
    }

    static func make(_ e: GameEngine, companyID: Int) -> BrandSummary {
        guard let co = e.state.company(companyID) else {
            return BrandSummary(city: "", awareness: 0, brand: BrandValue(reputation: 0, yearsTrading: 0, reach: 0, awards: 0), places: [])
        }
        let lines: [BusinessLocations.Line] = e.locationLines(companyID: companyID)
        let awareness: Double = min(100, max(0, co.awareness))
        let settling: [(building: AssetRef, known: Double)] = e.settlingLocations(companyID: companyID)
        let places: [KnownPlace] = lines.compactMap { (line: BusinessLocations.Line) -> KnownPlace? in
            let new: Double? = settling.first { $0.building == line.building }?.known
            if new == nil && lines.count < 2 { return nil }
            return KnownPlace(id: line.id, title: line.title, share: awareness / 100 * (new ?? 1), settling: new != nil)
        }
        return BrandSummary(city: e.cityName(co), awareness: awareness, brand: BrandValues.company(e.state, co), places: places)
    }
}

struct GrowthPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var close: () -> Void
    var customers: (() -> Void)?
    @State private var tab: GrowthTab
    @State private var pending: PendingAction?
    @State private var shown: ResearchReport?
    @State private var addingService: Bool?

    init(companyID: Int, tab: GrowthTab = .brand, close: @escaping () -> Void, customers: (() -> Void)? = nil) {
        self.companyID = companyID
        self.close = close
        self.customers = customers
        _tab = State(initialValue: tab)
    }

    var body: some View {
        if let service = addingService {
            NewItemSheet(companyID: companyID, isService: service, onClose: { addingService = nil },
                         onHireAdvisor: { close(); store.push(.hire(companyID)) }, onAdded: { (_: String) in addingService = nil })
        } else if let report = shown, let e = store.engine, let co = e.state.company(companyID) {
            ResearchReportPaper(engine: e, company: co, report: report, back: { shown = nil }, close: close,
                                add: { (service: Bool) in addingService = service })
        } else if let e = store.engine, let co = e.state.company(companyID) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                CompanyPageArt(height: 220) { CompanyBackdrop(backdropID: e.companyBackdrop(companyID: co.id), tradeID: co.type) }
                Text(co.name).mbText(.caption, color: MB.inkSoft)
                if e.showsMarketResearch(companyID: companyID) {
                    MBSegmented(selection: $tab, items: GrowthTab.allCases, title: { (t: GrowthTab) -> String in t.rawValue }, style: .tabs,
                                label: "Growth sections", identifier: { (t: GrowthTab) -> String in "growth-tab-" + t.rawValue.lowercased() })
                }
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    switch e.showsMarketResearch(companyID: companyID) ? tab : .brand {
                    case .brand: brand(e)
                    case .research: research(e, co)
                    }
                }
                .mbSectionSlide(tab, in: GrowthTab.allCases)
            }
            .mbConfirm($pending)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: close)
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    private func brand(_ e: GameEngine) -> some View {
        let s: BrandSummary = store.summary("brand.\(companyID)") { (engine: GameEngine) -> BrandSummary in
            BrandSummary.make(engine, companyID: companyID)
        } ?? BrandSummary.make(e, companyID: companyID)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(s.headline).mbText(.pageTitle, color: MB.inkBright)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            MBMeterRow(title: s.city, value: Figures.percentPoints(s.awareness, decimals: 0), detail: StandingWords.awareness(s.awareness), fraction: s.awareness / 100)
            ForEach(s.places) { (p: KnownPlace) in
                MBMeterRow(title: p.title, value: Figures.percent(p.share, decimals: 0), detail: p.settling ? "New place, still becoming known" : "", fraction: p.share)
            }
            Text("Make it stronger").mbText(.cardTitle, color: MB.inkBright).padding(.top, MB.Space.m)
            ForEach(e.brandActionOffers(companyID: companyID)) { (o: BrandActions.Offer) in
                brandActionRow(o, e)
                MBHairline()
            }
            surveyRow(e)
            stronger(.star, "Marketing", "More people hear of you", "growth-marketing") { store.openCompany(companyID, section: .marketing) }
            MBHairline()
            stronger(.team, "Customers", "What they think of you", "growth-customers") { openCustomers() }
            MBMeterRow(title: "Brand strength", value: BrandWords.label(score: s.brand.score), fraction: s.brand.score / 100)
                .padding(.top, MB.Space.m)
            strength("Reputation", BrandWords.level(value: s.brand.reputation, of: 40))
            strength("Years trading", BrandWords.level(value: s.brand.yearsTrading, of: 15))
            strength("Reach", BrandWords.level(value: s.brand.reach, of: 25))
            strength("Awards", BrandWords.level(value: s.brand.awards, of: 20))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func surveyRow(_ e: GameEngine) -> some View {
        if LaterFeatures.offers(.marketResearch), let co = e.state.company(companyID), e.unlockItem("research", companyID: companyID)?.unlocked != false,
           let o = e.researchOptions(companyID: companyID).first,
           !MarketResearch.pending(co).contains(where: { (x: (optionID: String, dueWeek: Int)) -> Bool in x.optionID == o.id }) {
            let cur: Currency = e.currency(for: co)
            Button { ask(o, cur) } label: {
                MBRow(title: o.title, subtitle: "Report in " + o.weeks.weeksText,
                      leading: { MBIconView(.document, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(cur.compact(o.cost)).mbText(.rowFigure, color: MB.ink) })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("growth-survey")
            MBHairline()
        }
    }

    private func openCustomers() {
        guard let customers else {
            store.openCompany(companyID, section: .customers)
            return
        }
        close()
        customers()
    }

    @ViewBuilder private func brandActionRow(_ o: BrandActions.Offer, _ e: GameEngine) -> some View {
        if let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            let effect: String = o.kind == .newLook ? "Better known" : "Better name"
            Button {
                buy(o, cur)
            } label: {
                MBRow(title: o.kind.title, subtitle: o.refusal ?? effect + ", +" + Figures.percentPoints(o.gain, decimals: 0),
                      leading: { MBIconView(o.kind == .newLook ? .star : .team, size: MB.Icon.m, color: MB.brass) },
                      trailing: { Text(cur.compact(o.cost)).mbText(.rowFigure, color: o.refusal == nil ? MB.ink : MB.inkFaint) })
            }
            .buttonStyle(MBRowButtonStyle())
            .disabled(o.refusal != nil)
            .accessibilityIdentifier("growth-" + o.kind.rawValue.lowercased())
        }
    }

    private func buy(_ o: BrandActions.Offer, _ cur: Currency) {
        let cid: Int = companyID
        let kind: BrandActions.Kind = o.kind
        pending = PendingAction(title: "\(kind.title)?", message: "Paid now from your account. It can be done again in \(kind.cooldownWeeks.weeksText).",
                                button: "Pay \(cur.compact(o.cost))", amount: o.cost, currency: cur, tone: .investment, icon: "sparkles") {
            if let why = store.act({ $0.runBrandAction(companyID: cid, kind: kind) }) ?? nil {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                store.show("\(kind.title) is done.", tone: "good")
            }
        }
    }

    private func strength(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.caption, color: MB.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private func stronger(_ icon: MBIcon, _ title: String, _ detail: String, _ identifier: String, _ go: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            close()
            go()
        } label: {
            MBRow(title: title, subtitle: detail, chevron: true, leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func research(_ e: GameEngine, _ co: Company) -> some View {
        if let lock = e.unlockItem("research", companyID: co.id), !lock.unlocked {
            Text(lock.reason == LevelGates.lockLine(.research) ? LevelGates.explained(.research) : lock.reason)
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let cur: Currency = e.currency(for: co)
            let waiting: [(optionID: String, dueWeek: Int)] = MarketResearch.pending(co)
            let options: [ResearchOption] = e.researchOptions(companyID: companyID).filter { (o: ResearchOption) -> Bool in
                LaterFeatures.offers(.marketResearch) || waiting.contains { (x: (optionID: String, dueWeek: Int)) -> Bool in x.optionID == o.id }
            }
            let reports: [ResearchReport] = Array(e.research(companyID: companyID).reversed())
            VStack(alignment: .leading, spacing: MB.Space.s) {
                ForEach(options) { (o: ResearchOption) -> AnyView in
                    AnyView(optionRow(o, cur, waiting.first { (x: (optionID: String, dueWeek: Int)) -> Bool in x.optionID == o.id }?.dueWeek))
                }
                if LaterFeatures.offers(.marketResearch) { Text("A market advisor halves cost and time.").mbText(.caption, color: MB.inkSoft) }
                reportList(reports)
            }
        }
    }

    private func optionRow(_ o: ResearchOption, _ cur: Currency, _ dueWeek: Int?) -> some View {
        VStack(spacing: 0) {
            Button { ask(o, cur) } label: {
                HStack(alignment: .top, spacing: MB.Space.m) {
                    MBIconView(.document, size: MB.Icon.m, color: MB.brass)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(o.title).mbText(.name, color: MB.ink)
                        Text(o.detail).mbText(.caption, color: MB.inkSoft)
                        Text(dueWeek.map { "On its way \u{00B7} " + GameCalendar.dateString(week: $0) } ?? "Report in " + o.weeks.weeksText)
                            .mbText(.caption, color: dueWeek == nil ? MB.brass : MB.gain)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    if dueWeek == nil { Text(cur.compact(o.cost)).mbText(.rowFigure, color: MB.ink) }
                }
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .disabled(dueWeek != nil)
            .accessibilityIdentifier("research-buy-" + o.id)
            MBHairline()
        }
    }

    @ViewBuilder private func reportList(_ reports: [ResearchReport]) -> some View {
        if !reports.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Delivered").mbText(.caption, color: MB.inkSoft)
                ForEach(reports) { (r: ResearchReport) -> AnyView in AnyView(reportBlock(r)) }
            }
        }
    }

    private func reportBlock(_ r: ResearchReport) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(ResearchWords.title(r) + " \u{00B7} " + GameCalendar.dateString(week: r.day / 7)).mbText(.rowFigure, color: MB.ink)
            ForEach(r.findings, id: \.self) { (f: String) -> AnyView in
                AnyView(Text(f).mbText(.caption, color: MB.inkSoft))
            }
            Button { shown = r } label: {
                HStack(spacing: MB.Space.xs) {
                    Text("Open report").mbText(.bodyStrong, color: MB.brass)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.brass)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("research-open-\(r.id)")
        }
    }

    private func ask(_ o: ResearchOption, _ cur: Currency) {
        let cid: Int = companyID
        let oid: String = o.id
        let title: String = o.title
        let weeks: Int = o.weeks
        pending = PendingAction(title: "Order \(title.lowercased())?", message: "Paid now from your account. The report arrives in \(weeks.weeksText).", button: "Order for \(cur.compact(o.cost))", amount: o.cost, currency: cur, tone: .info, icon: "doc.text.magnifyingglass") {
            let r = store.act { $0.buyResearch(companyID: cid, optionID: oid) }
            if case .refused(let why)? = r { MBHaptics.play(.refuse); store.show(why, tone: "warn") }
            else { store.show("\(title) ordered.", tone: "good") }
        }
    }
}

enum BrandWords {
    static func label(score: Double) -> String {
        if score < 10 { return "Unknown" }
        if score < 25 { return "Emerging" }
        if score < 40 { return "Known locally" }
        if score < 55 { return "Established" }
        if score < 70 { return "Respected" }
        if score < 85 { return "Trusted" }
        return "Iconic"
    }

    static func plain(score: Double) -> String {
        if score < 10 { return "Nobody knows your name yet" }
        if score < 25 { return "Few people know your name yet" }
        if score < 55 { return "People nearby know your name" }
        return "Your name is well known"
    }

    static func level(value: Double, of most: Double) -> String {
        let share: Double = most > 0 ? value / most : 0
        if share < 0.25 { return "Weak" }
        if share < 0.5 { return "Fair" }
        if share < 0.75 { return "Strong" }
        return "Excellent"
    }
}
