import SwiftUI

struct AdminOverviewSection: View {
    let model: AdminModel
    let showsFeedback: Bool
    let open: (AdminApp.Section) -> Void

    private var summary: AdminOverviewSummary {
        AdminOverviewSummary.make(launch: model.launch, waiting: model.confirmations.count, computers: model.computers,
                                  crashes: model.crashes, gifts: model.console?.gifts ?? [], events: model.console?.events)
    }

    var body: some View {
        let s: AdminOverviewSummary = summary
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            status(s)
            ForEach(AdminGroup.allCases) { (g: AdminGroup) in group(g) }
            latest
        }
    }

    private func status(_ s: AdminOverviewSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeadline(label: "Game") { Text(s.status).mbText(.dashFigure, color: s.maintenance == true ? MB.caution : MB.ink) }
            MBFigureGrid(items: figures(s), columns: 2)
                .mbCard()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("admin-overview")
    }

    private func figures(_ s: AdminOverviewSummary) -> [MBFigureItem] {
        [MBFigureItem(label: "Changes waiting", value: "\(s.waitingChanges)", tint: s.waitingChanges > 0 ? MB.caution : MB.ink),
         MBFigureItem(label: "Computer players running", value: s.computers),
         MBFigureItem(label: "Crash reports", value: "\(s.crashReports)", tint: s.crashReports > 0 ? MB.loss : MB.ink),
         MBFigureItem(label: "Open gift codes", value: "\(s.openGiftCodes)"),
         MBFigureItem(label: "Lowest build allowed", value: s.minBuild.map { (n: Int) -> String in "\(n)" } ?? "\u{2013}"),
         MBFigureItem(label: "Event now", value: s.eventNow)]
    }

    private func group(_ g: AdminGroup) -> some View {
        MBCardSection(g.rawValue) {
            MBRowStack {
                ForEach(g.sections.filter { (s: AdminApp.Section) -> Bool in s != .feedback || showsFeedback }) { (s: AdminApp.Section) in row(s) }
            }
        }
    }

    private func row(_ s: AdminApp.Section) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(s)
        } label: {
            MBRow(title: s.rawValue, subtitle: s.detail, chevron: true, leading: { MBIconWell(icon: s.icon) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("admin-overview-" + s.id)
    }

    @ViewBuilder private var latest: some View {
        if !model.audit.isEmpty {
            MBCardSection("Latest changes") {
                MBRowStack(inset: 0) {
                    ForEach(Array(model.audit.prefix(3))) { (e: AuditEntry) in
                        AdminRow(title: e.title, detail: e.actor + " \u{00B7} " + e.at.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
        }
    }
}

extension AdminApp.Section {
    var detail: String {
        switch self {
        case .overview: return "The game at a glance."
        case .launch: return "Maintenance, lowest build and crashes."
        case .prices: return "Gold prices in the store."
        case .limits: return "How often an offer can be bought."
        case .gifts: return "Make and follow gift codes."
        case .grant: return "Send gold, items or boxes to a player."
        case .feedback: return "What players sent from the app."
        case .events: return "The event rotation."
        case .tools: return "Changes to your own account."
        case .rules: return "World rules for every player."
        case .queue: return "Changes waiting for a decision."
        case .computers: return "Computer players and their listings."
        case .world: return "Elections and the president."
        case .log: return "Every administrator change."
        }
    }

    var icon: MBIcon {
        switch self {
        case .overview: return .stats
        case .launch: return .rocket
        case .prices: return .tag
        case .limits: return .sort
        case .gifts: return .gift
        case .grant: return .personPlus
        case .feedback: return .feedback
        case .events: return .calendar
        case .tools: return .wrench
        case .rules: return .scales
        case .queue: return .hourglass
        case .computers: return .laptop
        case .world: return .globe
        case .log: return .document
        }
    }
}
