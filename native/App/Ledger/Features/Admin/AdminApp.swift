import SwiftUI
import Simulation

struct AdminApp: View {
    enum Section: String, CaseIterable, Identifiable {
        case overview = "Overview", usage = "Usage", reports = "Reports", launch = "Launch", prices = "Prices", limits = "Limits", gifts = "Gift codes", grant = "Grant", feedback = "Feedback", events = "Events", tools = "Test tools", rules = "Rules", queue = "Queue", computers = "Computers", world = "World", roads = "Roads", log = "Log", city = "City", town = "Town", map = "Map", tax = "Tax"
        var id: String { rawValue }

        var heading: String {
            switch self {
            case .town: return "Next town"
            case .map: return "City map"
            case .tax: return "Small shop tax"
            case .log: return "Action log"
            default: return rawValue
            }
        }
    }

    @Environment(\.mbMotion) private var motion
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var model = AdminModel()
    @State private var cityModel = AdminCityModel()
    @State private var feedbackModel: AdminFeedbackModel?
    private let feedbackAccess = FeedbackAccess.shared
    @DayKept("admin") private var section: Section = .overview
    @State private var pending: PendingAction?

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.l) {
            AdminRail(sections: rail, current: section, badges: badges, open: { (s: Section) -> Void in open(s) })
            VStack(alignment: .leading, spacing: MB.Space.s) {
                header
                page
            }
        }
        .padding(.leading, MB.Space.s)
        .mbAppPage()
        .mbConfirm($pending)
        .task {
            if feedbackModel == nil { feedbackModel = AdminFeedbackModel(service: online.service) }
            if StoreSession.shared.isAdmin || TestHooks.shared.feedbackPreview { await feedbackAccess.refresh(using: online.service) }
        }
        .task { if StoreSession.shared.isAdmin { await model.load() } }
        .task(id: section) {
            guard StoreSession.shared.isAdmin else { return }
            await cityModel.load(country: store.engine?.state.homeCountryCode ?? "")
            if section == .log { await model.load() }
        }
        .task { take(store.appRequest) }
        .onChange(of: store.appRequest) { _, r in take(r) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("admin-app")
    }

    private func take(_ r: AppRequest?) {
        if case .world(_)? = r { section = .world }
    }

    private var adminScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if TestHooks.shared.feedbackPreview {
                    if let feedbackModel { AdminFeedbackSection(model: feedbackModel, pending: $pending) }
                } else if !StoreSession.shared.isAdmin {
                    AdminCard {
                        HStack(spacing: MB.Space.m) {
                            MBGlyphView(glyph: MBGlyph.lock, size: MB.Icon.l, tint: MB.inkFaint)
                            Text("The server does not list this account as an administrator.").mbText(.body, color: MB.inkSoft)
                        }
                    }
                } else {
                    if let failure = model.failure { AdminBanner(text: failure, tint: MB.loss) }
                    if let saved = model.saved { AdminBanner(text: saved, tint: MB.gain) }
                    if section == .overview { FreePlayerSwitch() }
                    if model.console == nil {
                        if model.loading {
                            MBSkeletonCard(kind: .strip)
                        } else {
                            Text("Nothing loaded yet. Pull to try again.").mbText(.caption, color: MB.inkFaint)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, MB.Space.xl)
                        }
                    } else {
                        content
                    }
                }
            }
            .environment(\.mbButtonLoading, model.busy)
            .padding(.trailing, MB.Space.page).padding(.top, MB.Space.xs).padding(.bottom, MB.Space.xxl)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden).noSidewaysDrag()
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            await model.load()
            await cityModel.load(country: store.engine?.state.homeCountryCode ?? "")
        }
    }

    private var rail: [[Section]] {
        guard StoreSession.shared.isAdmin else { return [] }
        let groups: [[Section]] = AdminGroup.allCases.map { (g: AdminGroup) -> [Section] in
            g.sections.filter { (s: Section) -> Bool in s != .feedback || feedbackAccess.canRead }
        }
        return [[Section.overview]] + groups
    }

    private var badges: [Section: Int] {
        var found: [Section: Int] = [:]
        if !model.confirmations.isEmpty { found[.queue] = model.confirmations.count }
        if let open = model.reports?.open, open > 0 { found[.reports] = open }
        return found
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                Text(StoreSession.shared.isAdmin ? section.heading : PhoneApp.admin.title)
                    .mbText(.screenTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                MBAppTools(place: PhoneApp.admin.title)
            }
            .mbHeaderRow(inset: 0)
            if StoreSession.shared.isAdmin {
                if let maintenance = model.launch?.maintenance { serverState(maintenance) }
                Text(cityModel.subtitle(section) ?? section.detail).mbText(.caption).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.trailing, MB.Space.page)
    }

    private func serverState(_ maintenance: Bool) -> some View {
        HStack(spacing: MB.Space.snug) {
            Circle().fill(MBInk(maintenance ? MB.caution : MB.gain)).frame(width: MB.Space.s, height: MB.Space.s)
            Text(AdminOverviewSummary.make(launch: model.launch, waiting: 0, computers: nil, crashes: [], gifts: [], events: nil).status)
                .mbText(.caption, color: MB.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private var page: some View {
        ZStack(alignment: .top) {
            Group {
                if StoreSession.shared.isAdmin, section == .world {
                    WorldPanel()
                } else {
                    adminScroll
                }
            }
            .id(section)
            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.asymmetric(insertion: .opacity.combined(with: .offset(y: MB.Space.xl)), removal: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func open(_ s: Section) {
        withAnimation(MBMotion.resolved(.enter, motion)) { section = s }
        model.saved = nil
        model.failure = nil
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .overview: AdminOverviewSection(model: model, open: { (s: Section) -> Void in open(s) })
        case .launch:
            AdminLaunchSection(model: model, pending: $pending)
            AdminStorefrontSection(pending: $pending)
            AdminSeasonSection(pending: $pending)
        case .prices: AdminPricesSection(model: model, pending: $pending)
        case .limits: AdminLimitsSection(model: model, pending: $pending)
        case .gifts: AdminGiftsSection(model: model, pending: $pending)
        case .grant: AdminGrantSection(model: model, pending: $pending)
        case .feedback: if let feedbackModel { AdminFeedbackSection(model: feedbackModel, pending: $pending) }
        case .events: AdminEventsSection(model: model, pending: $pending)
        case .tools: AdminToolsSection(model: model, pending: $pending)
        case .rules: AdminRulesSection(model: model, pending: $pending)
        case .queue: AdminQueueSection(model: model, pending: $pending)
        case .computers: AdminComputersSection(model: model, pending: $pending)
        case .world: EmptyView()
        case .roads: AdminRoadsSection(pending: $pending)
        case .log: AdminLogSection(model: model)
        case .usage: AdminUsageSection(model: model)
        case .city: AdminCitySection(model: cityModel)
        case .town: AdminTownSection(model: cityModel, pending: $pending)
        case .map: AdminCityMapSection(model: cityModel, pending: $pending)
        case .tax: AdminShopTaxSection(model: cityModel, pending: $pending)
        case .reports: AdminReportsSection(model: model, pending: $pending)
        }
    }
}

enum AdminKit {
    static func number(_ text: String) -> Int? { Int(text.filter { (c: Character) -> Bool in c.isNumber }.prefix(9)) }

    static func boxName(_ id: String) -> String { BoxKind(rawValue: id)?.title ?? id }

    static func itemName(_ id: String) -> String { GoldCosmetics.cosmetic(id)?.item.title ?? id }

    static func contents(gold: Int, items: [String], boxes: [String: Int]) -> String {
        var parts: [String] = []
        if gold > 0 { parts.append(StoreText.gold(gold)) }
        parts += items.map { (i: String) -> String in itemName(i) }
        parts += boxes.keys.sorted().map { (k: String) -> String in "\(boxes[k] ?? 0) \u{00D7} " + boxName(k) }
        return parts.isEmpty ? "Nothing" : parts.joined(separator: ", ")
    }
}

struct AdminRail: View {
    let sections: [[AdminApp.Section]]
    let current: AdminApp.Section
    let badges: [AdminApp.Section: Int]
    let open: (AdminApp.Section) -> Void

    private static let width: CGFloat = 60

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbAccent) private var accent
    @Namespace private var space

    var body: some View {
        VStack(spacing: MB.Space.s) {
            MBAppBack()
            ScrollView {
                VStack(spacing: MB.Space.xs) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { (i: Int, group: [AdminApp.Section]) in
                        if i > 0 { MBHairline().padding(.horizontal, MB.Space.l) }
                        ForEach(group) { (s: AdminApp.Section) in item(s) }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
        }
        .frame(width: Self.width)
    }

    private func item(_ s: AdminApp.Section) -> some View {
        let on: Bool = s == current
        let count: Int = badges[s] ?? 0
        let shape = RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous)
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            open(s)
        } label: {
            VStack(spacing: MB.Space.xxs) {
                MBIconView(s.icon, size: MB.Icon.l, color: on ? MB.brassInk : MB.inkSoft)
                Text(s.rawValue).mbText(.caption, color: on ? MB.brassInk : MB.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, MB.Space.xxs)
            }
                .frame(width: Self.width, height: Self.width)
                .background {
                    if on {
                        if reduceMotion {
                            shape.fill(accent.color)
                        } else {
                            shape.fill(accent.color).matchedGeometryEffect(id: "rail", in: space)
                        }
                    }
                }
                .overlay(alignment: .topTrailing) { if count > 0 { MBBadge(count: count) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(s.rawValue)
        .accessibilityValue(count > 0 ? "\(count) new" : "")
        .accessibilityIdentifier("admin-section-" + s.id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct AdminSplit<Content: View>: View {
    var alignment: VerticalAlignment = .center
    @ViewBuilder var content: () -> Content
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
                                                         : AnyLayout(HStackLayout(alignment: alignment, spacing: MB.Space.s))
        layout { content() }
    }
}

struct AdminCard<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }
}

struct AdminBanner: View {
    var text: String
    var tint: Color
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        Text(text).mbText(.caption, color: tint).fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.m).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MBInk(tint).opacity(0.12)))
            .accessibilityAddTraits(.updatesFrequently)
    }
}

struct AdminHeading: View {
    var title: String
    var note: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.cardTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            if !note.isEmpty { Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct AdminField: View {
    var title: String
    @Binding var text: String
    var number: Bool = false
    var id: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.caption, color: MB.inkFaint)
            MBField(text: $text, isAmount: number)
                .accessibilityLabel(title)
                .accessibilityIdentifier(id)
        }
    }
}

struct AdminRow: View {
    var title: String
    var detail: String = ""
    var value: String = ""
    var valueTint: Color = MB.ink
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let stacks: Bool = type.isAccessibilitySize
        let layout: AnyLayout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs)) : AnyLayout(HStackLayout(spacing: MB.Space.m))
        layout {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !value.isEmpty { Text(value).mbText(.rowFigure, color: valueTint) }
        }
        .padding(.vertical, MB.Space.xs)
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
    }
}

struct AdminItemPicker: View {
    @Binding var chosen: String?
    @State private var query = ""

    private var matches: [GoldCosmetic] {
        let q: String = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 2 else { return [] }
        return Array(GoldCosmetics.everything.filter { (c: GoldCosmetic) -> Bool in
            (c.source == .box || c.source == .store) && (c.item.title.lowercased().contains(q) || c.id.lowercased().contains(q))
        }.prefix(8))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if let chosen {
                HStack {
                    AdminRow(title: AdminKit.itemName(chosen), detail: GoldCosmetics.cosmetic(chosen)?.kindLabel ?? "")
                    Button { MBHaptics.play(.tick); self.chosen = nil } label: {
                        MBSymbolView("xmark.circle.fill").mbText(.cardTitle, color: MB.inkFaint).frame(width: MB.Space.touch, height: MB.Space.touch)
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityLabel("Remove the item")
                }
            } else {
                AdminField(title: "Find an item by name", text: $query, id: "admin-item-search")
                ForEach(matches) { (c: GoldCosmetic) in
                    Button { MBHaptics.play(.tick); chosen = c.id; query = "" } label: {
                        AdminRow(title: c.item.title, detail: c.kindLabel + " \u{00B7} " + c.rarity.title)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("admin-item-" + c.id)
                }
            }
        }
    }
}

struct FreePlayerSwitch: View {
    private let session = StoreSession.shared

    var body: some View {
        AdminCard {
            AdminSplit {
                AdminRow(title: "View as free player", detail: session.viewAsFree ? "Pro, unlocks and admin gold are hidden. Nothing is lost." : "Hide Pro, unlocks and admin gold to see what a free player sees.")
                MBSwitch(isOn: Binding(get: { session.viewAsFree }, set: { (on: Bool) in session.setViewAsFree(on) }), label: "View as free player")
                    .accessibilityIdentifier("admin-view-free")
            }
        }
    }
}
