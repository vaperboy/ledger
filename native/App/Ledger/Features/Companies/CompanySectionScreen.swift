import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct CompanySectionScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var section: CompanySection
    @State private var moneyPart: CompanyMoneyPart = .summary

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll {
                content(co, e)
            }
            .mbScreen(title: title(co), subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: section.rawValue)
        }
    }

    private func title(_ co: Company) -> String {
        switch section {
        case .book: return "Book of business"
        case .energy: return co.type == "power" ? "The plant" : "The fields"
        case .salmon: return "The farm"
        case .club: return "The club"
        default: return section.rawValue
        }
    }

    @ViewBuilder private func content(_ co: Company, _ e: GameEngine) -> some View {
        switch section {
        case .setup:
            CompanySetupScreen(engine: e, company: co)
        case .book: CompanyFinanceBook(engine: e, company: co)
        case .energy: CompanyEnergy(engine: e, company: co)
        case .salmon: CompanySalmon(engine: e, company: co)
        case .club: CompanyClub(engine: e, company: co)
        case .chain: EntityExpansionView(companyID: co.id)
        default:
            MBEmptyState.nothingFound(title: "Nothing here", actionTitle: "Back") { dismiss() }
        }
    }
}

struct CompanyMorePages: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var pages: [CompanySection]
    var ruled = false

    var body: some View {
        let available: [CompanySection] = CompanyDetailView.availableSections(company, engine)
        let list: [CompanySection] = pages.filter { available.contains($0) }
        if !list.isEmpty {
            if ruled {
                rows(list)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text("More for this business").mbText(.cardTitle, color: MB.ink)
                    rows(list)
                }
            }
        }
    }

    @ViewBuilder private func rows(_ list: [CompanySection]) -> some View {
        ForEach(Array(list.enumerated()), id: \.element) { (n: Int, s: CompanySection) in
            if ruled || n > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
            Button { store.openCompany(company.id, section: s) } label: {
                MBRow(title: s.rawValue, chevron: true) { mark(s) }
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("company-page-\(s)")
        }
    }

    @ViewBuilder private func mark(_ s: CompanySection) -> some View {
        switch s {
        case .energy: thumbnail(heroKey)
        case .salmon: thumbnail(.cell(sheet: "items", cell: "fishing_gear"))
        case .book: well(.bank)
        case .club: well(.flag)
        default: well(.group)
        }
    }

    private var heroKey: MBArtKey {
        let prem = company.value("prem")
        let m2: Double = prem["m2"].double > 0 ? prem["m2"].double : (engine.tradeInfo(companyID: company.id)?.premisesM2 ?? 0)
        let kind: String? = prem["kind"].isNull ? engine.tradeInfo(companyID: company.id)?.premisesKind : prem["kind"].string
        return TradeArt.hero(tradeID: company.type, premisesKind: kind, squareMetres: m2, companyID: company.id)
    }

    private func thumbnail(_ key: MBArtKey) -> some View {
        MBArt(key)
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
    }

    private func well(_ icon: MBIcon) -> some View {
        MBIconView(icon, size: MB.Icon.l, color: MB.brass)
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(MB.well))
    }
}

struct ProjectsSummary: ScreenSummary {
    var hasBoard: Bool
    var running: [ProjectTimeline]

    static func make(_ e: GameEngine, companyID: Int) -> ProjectsSummary {
        let lines: [ProjectTimeline] = e.projectTimelines().filter { $0.companyID == companyID }
        return ProjectsSummary(
            hasBoard: e.projectBoard(companyID: companyID) != nil,
            running: lines.filter { $0.kind == .job || $0.kind == .event || $0.kind == .development })
    }
}

struct CompanyProjectsPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let summary: ProjectsSummary? = store.summary("projects.\(company.id)") { ProjectsSummary.make($0, companyID: company.id) }
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let s = summary, s.hasBoard {
                if s.running.isEmpty {
                    Text("Nothing running at the moment.").mbText(.body, color: MB.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mbCard()
                }
                ForEach(s.running) { (l: ProjectTimeline) in JobCard(line: l) }
                CompanyProjects(engine: engine, company: company)
            }
        }
    }
}

private struct JobCard: View {
    var line: ProjectTimeline

    var body: some View {
        let stage: String = line.stages.first(where: { $0.state == .current })?.name ?? ""
        let due: String = line.dueWeek.map { "due " + GameCalendar.dateString(week: $0, dayOffset: 0) } ?? ""
        let sub: String = [line.subtitle, stage, due].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(line.title).mbText(.name, color: MB.ink).lineLimit(2)
                if !sub.isEmpty { Text(sub).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
            }
            Spacer(minLength: MB.Space.s)
            if let p = line.progress {
                MBRingGauge(value: p, label: "Done", tone: .brass, size: .s44, centre: NumberStyle.home.percentPoints(min(1, max(0, p)) * 100, decimals: 0))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .onChange(of: line.progress ?? 0) { old, new in
            if old < 1 && new >= 1 { MBHaptics.play(.stamp) }
        }
    }
}
