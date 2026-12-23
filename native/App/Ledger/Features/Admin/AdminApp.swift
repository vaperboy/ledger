import SwiftUI
import Simulation

struct AdminApp: View {
    enum Section: String, CaseIterable, Identifiable {
        case overview = "Overview", launch = "Launch", prices = "Prices", limits = "Limits", gifts = "Gift codes", grant = "Grant", feedback = "Feedback", events = "Events", tools = "Test tools", rules = "Rules", queue = "Queue", computers = "Computers", world = "World", log = "Log"
        var id: String { rawValue }
    }

    @Environment(\.mbMotion) private var motion
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var model = AdminModel()
    @State private var feedbackModel: AdminFeedbackModel?
    private let feedbackAccess = FeedbackAccess.shared
    @State private var section: Section = .overview
    @State private var pending: PendingAction?

    private let accent: MBAccent = PhoneApp.admin.look.accentPair

    var body: some View {
        Group {
            if StoreSession.shared.isAdmin, section == .world {
                WorldPanel()
            } else {
                adminScroll
            }
        }
        .mbScreen(title: PhoneApp.admin.title, accent: accent, pinned: {
            if StoreSession.shared.isAdmin {
                picker
                    .padding(.horizontal, MB.Space.page)
                    .padding(.bottom, MB.Space.s)
            }
        }, trailing: { EmptyView() })
        .mbConfirm($pending)
        .task {
            if feedbackModel == nil { feedbackModel = AdminFeedbackModel(service: online.service) }
            if StoreSession.shared.isAdmin || TestHooks.shared.feedbackPreview { await feedbackAccess.refresh(using: online.service) }
        }
        .task { if StoreSession.shared.isAdmin { await model.load() } }
        .task { take(store.appRequest) }
        .onChange(of: store.appRequest) { _, r in take(r) }
        .accessibilityIdentifier("admin-app")
    }

    private func take(_ r: AppRequest?) {
        if case .world(_)? = r { section = .world }
    }

    private var adminScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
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
            .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s).padding(.bottom, MB.Space.xxl)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden).noSidewaysDrag()
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
    }

    private var picker: some View {
        MBSegmented(
            selection: Binding(
                get: { section },
                set: { (s: Section) in open(s) }),
            items: Section.allCases.filter { (s: Section) -> Bool in s != .feedback || feedbackAccess.canRead },
            title: { (s: Section) -> String in s.rawValue },
            style: .tabs,
            label: "Section",
            identifier: { (s: Section) -> String in "admin-section-" + s.id },
            badges: model.confirmations.isEmpty ? [:] : [.queue: model.confirmations.count])
    }

    private func open(_ s: Section) {
        withAnimation(MBMotion.resolved(.enter, motion)) { section = s }
        model.saved = nil
        model.failure = nil
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .overview: AdminOverviewSection(model: model, showsFeedback: feedbackAccess.canRead, open: { (s: Section) -> Void in open(s) })
        case .launch: AdminLaunchSection(model: model, pending: $pending)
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
        case .log: AdminLogSection(model: model)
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
            HStack(spacing: MB.Space.m) {
                AdminRow(title: "View as free player", detail: session.viewAsFree ? "Pro, unlocks and admin gold are hidden. Nothing is lost." : "Hide Pro, unlocks and admin gold to see what a free player sees.")
                MBSwitch(isOn: Binding(get: { session.viewAsFree }, set: { (on: Bool) in session.setViewAsFree(on) }), label: "View as free player")
                    .accessibilityIdentifier("admin-view-free")
            }
        }
    }
}
