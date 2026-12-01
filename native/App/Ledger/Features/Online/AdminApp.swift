import SwiftUI
import Simulation

/// The Admin app on the phone, shown only to administrator accounts: store prices, purchase limits, gift codes, grants
/// to a player, the event rotation, test tools on this account, world rules and the audit log, in one place.
struct AdminApp: View {
    enum Section: String, CaseIterable, Identifiable {
        case prices = "Prices", limits = "Limits", gifts = "Gift codes", grant = "Grant", events = "Events", tools = "Test tools", world = "World", log = "Log"
        var id: String { rawValue }
    }

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var model = AdminModel()
    @State private var section: Section = .prices
    @State private var pending: PendingAction?

    private let P: OutsidePalette = AdminKit.P

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                header
                if !StoreSession.shared.isAdmin {
                    AdminCard {
                        HStack(spacing: Theme.Space.m) {
                            LedgerGlyph(glyph: Glyph.lock, size: Theme.Icon.large, tint: P.inkFaint)
                            Text("The server does not list this account as an administrator.").textStyle(.body, tint: P.inkSoft)
                        }
                    }
                } else {
                    picker
                    if let failure = model.failure { AdminBanner(text: failure, tint: P.loss) }
                    if let saved = model.saved { AdminBanner(text: saved, tint: P.gain) }
                    if model.console == nil {
                        HStack {
                            Spacer()
                            if model.loading { ProgressView().tint(P.accent) } else { Text("Nothing loaded yet. Pull to try again.").textStyle(.caption, tint: P.inkFaint) }
                            Spacer()
                        }
                        .padding(.vertical, Theme.Space.xl)
                    } else {
                        content
                    }
                }
            }
            .padding(.horizontal, Theme.Space.page).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden).noSidewaysDrag()
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
        .outsideScreen(P)
        .confirmAction($pending)
        .task { if StoreSession.shared.isAdmin { await model.load() } }
        .accessibilityIdentifier("admin-app")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            OutsideBack()
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text("Admin").textStyle(.title, tint: P.ink).accessibilityAddTraits(.isHeader)
                Text("Every change is logged with your name").textStyle(.caption, tint: P.inkSoft)
            }
            Spacer(minLength: 0)
            if model.busy { ProgressView().tint(P.accent) }
        }
    }

    private var picker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.xs) {
                ForEach(Section.allCases) { (s: Section) in
                    let on: Bool = section == s
                    Button {
                        MBHaptics.play(.tick)
                        withAnimation(Motion.quick(reduceMotion)) { section = s }
                        model.saved = nil
                        model.failure = nil
                    } label: {
                        Text(s.rawValue).textStyle(.body, tint: on ? P.onAccent : P.inkSoft, weight: .semibold)
                            .padding(.horizontal, Theme.Space.m).frame(minHeight: 40)
                            .background(Capsule().fill(on ? P.accent : P.cardDeep))
                            .overlay(Capsule().strokeBorder(on ? Color.clear : P.line, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? AccessibilityTraits([.isButton, .isSelected]) : AccessibilityTraits.isButton)
                    .accessibilityIdentifier("admin-section-" + s.id)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .prices: AdminPricesSection(model: model, pending: $pending)
        case .limits: AdminLimitsSection(model: model, pending: $pending)
        case .gifts: AdminGiftsSection(model: model, pending: $pending)
        case .grant: AdminGrantSection(model: model, pending: $pending)
        case .events: AdminEventsSection(model: model, pending: $pending)
        case .tools: AdminToolsSection(model: model, pending: $pending)
        case .world: AdminWorldSection()
        case .log: AdminLogSection(model: model)
        }
    }
}

/// The palette and small parts every Admin app section shares.
enum AdminKit {
    static let P: OutsidePalette = .control

    /// A whole number typed in a field, or nil.
    static func number(_ text: String) -> Int? { Int(text.filter { (c: Character) -> Bool in c.isNumber }.prefix(9)) }

    static func boxName(_ id: String) -> String { BoxKind(rawValue: id)?.title ?? id }

    static func itemName(_ id: String) -> String { GoldCosmetics.cosmetic(id)?.item.title ?? id }

    /// What a gift or grant holds, in one line.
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
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(AdminKit.P.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(AdminKit.P.line, lineWidth: 0.8))
    }
}

struct AdminBanner: View {
    var text: String
    var tint: Color

    var body: some View {
        Text(text).textStyle(.caption, tint: tint).fixedSize(horizontal: false, vertical: true)
            .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.12)))
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// A section title with a one-line explanation under it.
struct AdminHeading: View {
    var title: String
    var note: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            Text(title).capsLabel(AdminKit.P.accent)
            if !note.isEmpty { Text(note).textStyle(.caption, tint: AdminKit.P.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// A text field on the control palette.
struct AdminField: View {
    var title: String
    @Binding var text: String
    var number: Bool = false
    var id: String

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(number ? .numberPad : .default)
            .textFieldStyle(.plain).font(.system(size: 16)).foregroundStyle(AdminKit.P.ink)
            .padding(.horizontal, Theme.Space.m).frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(AdminKit.P.cardDeep))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(AdminKit.P.line, lineWidth: 0.8))
            .accessibilityLabel(title)
            .accessibilityIdentifier(id)
    }
}

/// One row: a title, a quieter line under it and a value on the right.
struct AdminRow: View {
    var title: String
    var detail: String = ""
    var value: String = ""
    var valueTint: Color = AdminKit.P.ink

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).textStyle(.body, tint: AdminKit.P.ink).fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty { Text(detail).textStyle(.caption, tint: AdminKit.P.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: Theme.Space.s)
            if !value.isEmpty { Text(value).font(.system(.body, design: .monospaced).weight(.semibold)).foregroundStyle(valueTint) }
        }
        .padding(.vertical, Theme.Space.xs)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Finds a cosmetic that can be given (sold or won in boxes, never a Battle Pass reward) by its name.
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
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            if let chosen {
                HStack {
                    AdminRow(title: AdminKit.itemName(chosen), detail: GoldCosmetics.cosmetic(chosen)?.kindLabel ?? "")
                    Button { MBHaptics.play(.tick); self.chosen = nil } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(AdminKit.P.inkFaint).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove the item")
                }
            } else {
                AdminField(title: "Find an item by name", text: $query, id: "admin-item-search")
                ForEach(matches) { (c: GoldCosmetic) in
                    Button { MBHaptics.play(.tick); chosen = c.id; query = "" } label: {
                        AdminRow(title: c.item.title, detail: c.kindLabel + " \u{00B7} " + c.rarity.title)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("admin-item-" + c.id)
                }
            }
        }
    }
}

/// The world rules and the confirmation queue keep their own screen.
struct AdminWorldSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            AdminHeading(title: "World", note: "Rules every country plays by, and changes a president proposed that wait for an administrator.")
            NavigationLink { AdminScreen() } label: {
                AdminCard { AdminRow(title: "World rules and confirmations", detail: "Printing, taxes, price bands, electricity and funding", value: "\u{203A}") }
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("admin-open-world")
        }
    }
}
