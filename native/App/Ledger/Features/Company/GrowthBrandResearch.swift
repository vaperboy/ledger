import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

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
            .companyGrowthPage(isPresented: $open, companyID: company.id)
    }
}

private struct GrowthPagePresenter: ViewModifier {
    @Environment(GameStore.self) var store
    @Binding var isPresented: Bool
    var companyID: Int

    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .mbSheet(isPresented: $isPresented, title: "Research", detent: .page) {
                    GrowthPage(companyID: companyID, close: { isPresented = false })
                        .environment(store)
                }
                .modifier(CompanyColours(companyID: companyID))
        }
    }
}

extension View {
    func companyGrowthPage(isPresented: Binding<Bool>, companyID: Int) -> some View {
        modifier(GrowthPagePresenter(isPresented: isPresented, companyID: companyID))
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
    @State private var pending: PendingAction?
    @State private var shown: ResearchReport?
    @State private var addingService: Bool?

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
                research(e, co)
            }
            .mbConfirm($pending)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: close)
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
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
