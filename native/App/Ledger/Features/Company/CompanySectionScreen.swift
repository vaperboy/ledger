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

    var body: some View {
        if section == .marketing {
            MarketingPage(companyID: companyID)
        } else if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll {
                content(co, e)
            }
            .mbScreen(title: title(co), subtitle: co.name)
            .modifier(CompanyColours(companyID: companyID))
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: section.rawValue)
        }
    }

    private func title(_ co: Company) -> String { Self.title(section, tradeID: co.type) }

    static func title(_ section: CompanySection, tradeID: String) -> String {
        switch section {
        case .energy: return tradeID == "power" ? "Plant" : "Fields"
        case .salmon: return "Pens"
        case .club: return "The club"
        default: return section.rawValue
        }
    }

    @ViewBuilder private func content(_ co: Company, _ e: GameEngine) -> some View {
        switch section {
        case .setup:
            CompanySetupScreen(engine: e, company: co)
        case .energy: CompanyEnergy(engine: e, company: co)
        case .salmon: CompanySalmon(engine: e, company: co)
        case .club: CompanyClub(engine: e, company: co)
        case .growth: EntityExpansionView(companyID: co.id)
        case .suppliers: CompanySuppliers(engine: e, company: co)
        case .software: CompanySoftwareSection(engine: e, company: co)
        default:
            MBEmptyState.nothingFound(title: "Nothing here", actionTitle: "Back") { dismiss() }
        }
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
                MBRingGauge(value: p, label: "Done", tone: .brass, size: .s44, centre: Figures.percent(min(1, max(0, p)), decimals: 0))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .onChange(of: line.progress ?? 0) { old, new in
            if old < 1 && new >= 1 { MBHaptics.play(.stamp) }
        }
    }
}
