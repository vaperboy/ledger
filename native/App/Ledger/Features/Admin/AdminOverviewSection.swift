import SwiftUI

struct AdminOverviewSection: View {
    let model: AdminModel
    let open: (AdminApp.Section) -> Void
    @Environment(\.dynamicTypeSize) private var type

    private var summary: AdminOverviewSummary {
        AdminOverviewSummary.make(launch: model.launch, waiting: model.confirmations.count, computers: model.computers,
                                  crashes: model.crashes, gifts: model.console?.gifts ?? [], events: model.console?.events)
    }

    var body: some View {
        let s: AdminOverviewSummary = summary
        VStack(alignment: .leading, spacing: MB.Space.s) {
            crashTile(s)
            pair {
                AdminTile(label: "Changes waiting", value: "\(s.waitingChanges)", tint: s.waitingChanges > 0 ? MB.caution : MB.ink)
                AdminTile(label: "Computer players running", value: s.computers)
            }
            pair {
                AdminTile(label: "Open gift codes", value: "\(s.openGiftCodes)")
                AdminTile(label: "Lowest build allowed", value: s.minBuild.map { (n: Int) -> String in "\(n)" } ?? "\u{2013}")
            }
            pair {
                AdminTile(label: "Trades today", value: model.today.map { "\($0.trades)" } ?? "\u{2013}")
                AdminTile(label: "Open reports", value: model.reports.map { "\($0.open)" } ?? "\u{2013}", tint: (model.reports?.open ?? 0) > 0 ? MB.caution : MB.ink)
            }
            AdminTile(label: "Event now", value: s.eventNow)
            maintenance(s)
            AdminHealthSection(model: model)
            latest
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("admin-overview")
    }

    private func pair<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout { content() }
            .fixedSize(horizontal: false, vertical: true)
    }

    private func crashTile(_ s: AdminOverviewSummary) -> some View {
        let builds: [CrashBuild] = Array(model.crashes.sorted { (a: CrashBuild, b: CrashBuild) -> Bool in a.build < b.build }.suffix(24))
        return AdminTile(label: "Crash reports", value: "\(s.crashReports)", tint: s.crashReports > 0 ? MB.loss : MB.ink) {
            if !builds.isEmpty { AdminBuildBars(builds: builds) }
        }
    }

    private func maintenance(_ s: AdminOverviewSummary) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(.launch)
        } label: {
            AdminCard {
                AdminSplit {
                    Text("Maintenance mode").mbText(.body).frame(maxWidth: .infinity, alignment: .leading)
                    Text(s.maintenance.map { (on: Bool) -> String in on ? "On" : "Off" } ?? "\u{2013}")
                        .mbText(.bodyStrong, color: s.maintenance == true ? MB.caution : MB.inkSoft)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityIdentifier("admin-overview-launch")
    }

    @ViewBuilder private var latest: some View {
        if !model.audit.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Last changes").mbText(.caption).accessibilityAddTraits(.isHeader)
                    .padding(.top, MB.Space.l)
                MBRowStack(inset: 0) {
                    ForEach(Array(model.audit.prefix(3))) { (e: AuditEntry) in AdminLogLine(entry: e) }
                }
            }
        }
    }
}

struct AdminTile<Extra: View>: View {
    let label: String
    let value: String
    var tint: Color = MB.ink
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            VStack(alignment: .leading, spacing: MB.Space.snug) {
                Text(label).mbText(.caption).fixedSize(horizontal: false, vertical: true)
                Text(value).mbText(.heroFigure, color: tint).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            extra()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mbCard(lift: .flat)
    }
}

extension AdminTile where Extra == EmptyView {
    init(label: String, value: String, tint: Color = MB.ink) {
        self.init(label: label, value: value, tint: tint, extra: { EmptyView() })
    }
}

struct AdminBuildBars: View {
    let builds: [CrashBuild]
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private static let height: CGFloat = 60
    private static let bar: CGFloat = 8

    var body: some View {
        let top: Int = max(1, builds.map { (b: CrashBuild) -> Int in b.count }.max() ?? 1)
        HStack(alignment: .bottom, spacing: MB.Space.xs) {
            ForEach(builds) { (b: CrashBuild) in
                Rectangle()
                    .fill(b.id == builds.last?.id ? accent.color : palette.edge)
                    .frame(maxWidth: Self.bar)
                    .frame(height: max(MB.Space.xxs, Self.height * CGFloat(b.count) / CGFloat(top)))
                    .accessibilityElement()
                    .accessibilityLabel("Build \(b.build)")
                    .accessibilityValue("\(b.count)")
            }
        }
        .frame(height: Self.height, alignment: .bottom)
    }
}

extension AdminApp.Section {
    var detail: String {
        switch self {
        case .overview: return "The game at a glance."
        case .city: return "The town as it is now."
        case .town: return "One town at a time."
        case .map: return "Tram stops, parks and roads."
        case .tax: return "One rate for small shops in a town."
        case .usage: return "Who comes back and what is used."
        case .reports: return "Player reports. Answer within 24 hours."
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
        case .roads: return "Start road projects."
        case .log: return "Every administrator change."
        }
    }

    var icon: MBIcon {
        switch self {
        case .overview: return .stats
        case .city: return .globe
        case .town: return .plus
        case .map: return .pin
        case .tax: return .tag
        case .usage: return .chartUp
        case .reports: return .warning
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
        case .roads: return .flag
        case .log: return .document
        }
    }
}
