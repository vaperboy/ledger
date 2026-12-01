import SwiftUI
import Simulation

/// Every store price beside its catalogue price: change one for every player, or Reset it to the catalogue.
struct AdminPricesSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @State private var editing: String?
    @State private var draft = ""

    private let P: OutsidePalette = AdminKit.P
    private struct PriceGroup: Identifiable {
        var kind: String
        var title: String
        var note: String
        var id: String { kind }
    }

    private let groups: [PriceGroup] = [
        PriceGroup(kind: "box", title: "Boxes", note: "Every box sold for gold, the event boxes included."),
        PriceGroup(kind: "bundle", title: "Bundles", note: "Several boxes for one price."),
        PriceGroup(kind: "rarity", title: "Shelf rarities", note: "The price of a shelf, store or profile item of each rarity, unless the item has its own."),
        PriceGroup(kind: "item", title: "Items", note: "Save slots, today's shelf and every item that has its own price."),
        PriceGroup(kind: "service", title: "Services", note: "Gold paid to skip a wait or change a name.")
    ]

    var body: some View {
        let prices: [AdminPrice] = model.console?.prices ?? []
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            ForEach(groups) { (g: PriceGroup) in
                let rows: [AdminPrice] = prices.filter { (p: AdminPrice) -> Bool in p.kind == g.kind }
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        AdminHeading(title: g.title, note: g.note)
                        AdminCard {
                            VStack(spacing: 0) {
                                ForEach(Array(rows.enumerated()), id: \.element.key) { (i: Int, p: AdminPrice) in
                                    if i > 0 { Hairline() }
                                    row(p)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    static func name(_ p: AdminPrice) -> String {
        switch p.kind {
        case "box": return AdminKit.boxName(p.id)
        case "bundle":
            if let b = GoldStore.boxBundles.first(where: { (b: BoxBundle) -> Bool in b.id == p.id }) { return "\(b.count) \u{00D7} " + b.kind.title }
            return p.id
        case "rarity": return (BoxRarity(rawValue: p.id)?.title ?? p.id) + " item"
        case "item": return AdminKit.itemName(p.id)
        case "service":
            switch p.id {
            case "companyNameSkip": return "Skip the company name wait"
            case "usernameChange": return "Change the username"
            default: return p.id
            }
        default: return p.id
        }
    }

    private func row(_ p: AdminPrice) -> some View {
        let open: Bool = editing == p.key
        let name: String = Self.name(p)
        let catalogue: String = p.catalogue.map { (n: Int) -> String in StoreText.gold(n) } ?? "not sold"
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Button {
                MBHaptics.play(.tick)
                if open { editing = nil } else { editing = p.key; draft = p.current.map { (n: Int) -> String in String(n) } ?? "" }
            } label: {
                AdminRow(title: name, detail: p.overridden ? "Catalogue " + catalogue + " \u{00B7} changed" : "Catalogue price",
                         value: p.current.map { (n: Int) -> String in n.formatted() } ?? "\u{2013}", valueTint: p.overridden ? P.accent : P.ink)
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("admin-price-" + p.kind + "-" + p.id)
            if open { editor(p, name: name) }
        }
    }

    private func editor(_ p: AdminPrice, name: String) -> some View {
        let value: Int? = AdminKit.number(draft)
        let valid: Bool = (value ?? 0) >= 1 && (value ?? 0) <= 1_000_000 && value != p.current
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            AdminField(title: "Gold", text: $draft, number: true, id: "admin-price-field")
            HStack(spacing: Theme.Space.s) {
                Button("Reset") {
                    MBHaptics.play(.tick)
                    pending = PendingAction.online(title: "Back to the catalogue price?", effect: name.lowercased() + " costs the catalogue price again for every player from their next store refresh. The change is logged.",
                                                   button: "Reset", tone: .warning, icon: "arrow.uturn.backward") {
                        Task { if await model.setPrice(p, to: nil, name: name) { editing = nil } }
                    }
                }
                .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(!p.overridden || model.busy)
                .accessibilityIdentifier("admin-price-reset")
                Button("Save") {
                    MBHaptics.play(.tick)
                    guard let value else { return }
                    pending = PendingAction.online(title: "Change this price?", effect: name.lowercased() + " costs " + StoreText.gold(value) + " for every player from their next store refresh. The change is logged.",
                                                   button: "Change price", tone: .warning, icon: "tag") {
                        Task { if await model.setPrice(p, to: value, name: name) { editing = nil } }
                    }
                }
                .buttonStyle(PrimaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(!valid || model.busy)
                .accessibilityIdentifier("admin-price-save")
            }
        }
        .padding(.bottom, Theme.Space.s)
    }
}

/// How often each box bundle and money pack sells per account, per day or week.
struct AdminLimitsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @State private var editing: String?
    @State private var cap = 1
    @State private var weekly = false

    private let P: OutsidePalette = AdminKit.P

    var body: some View {
        let offers: [AdminOffer] = model.console?.offers ?? []
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            group("Bundles", "Box bundles. The featured one is the Offers card and always keeps a limit.", offers.filter { (o: AdminOffer) -> Bool in o.kind == "bundle" })
            group("Money packs", "Game money bought with gold.", offers.filter { (o: AdminOffer) -> Bool in o.kind == "money" })
        }
    }

    private func group(_ title: String, _ note: String, _ rows: [AdminOffer]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            AdminHeading(title: title, note: note)
            AdminCard {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.key) { (i: Int, o: AdminOffer) in
                        if i > 0 { Hairline() }
                        row(o)
                    }
                }
            }
        }
    }

    private func name(_ o: AdminOffer) -> String {
        if o.kind == "money" { return MoneyPacks.pack(o.id)?.name ?? o.id }
        if let b = GoldStore.boxBundles.first(where: { (b: BoxBundle) -> Bool in b.id == o.id }) { return "\(b.count) \u{00D7} " + b.kind.title }
        return o.id
    }

    private func limitText(_ o: AdminOffer) -> String {
        guard let c = o.cap else { return "No limit" }
        return "\(c) a " + (o.period ?? "day")
    }

    private func row(_ o: AdminOffer) -> some View {
        let open: Bool = editing == o.key
        let n: String = name(o)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Button {
                MBHaptics.play(.tick)
                if open { editing = nil } else { editing = o.key; cap = o.cap ?? 1; weekly = o.period == "week" }
            } label: {
                AdminRow(title: n, detail: StoreText.gold(o.price) + (o.featured ? " \u{00B7} featured" : ""), value: limitText(o), valueTint: o.cap == nil ? P.inkFaint : P.ink)
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("admin-limit-" + o.kind + "-" + o.id)
            if open { editor(o, name: n) }
        }
    }

    private func editor(_ o: AdminOffer, name: String) -> some View {
        let period: String = weekly ? "week" : "day"
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Stepper(value: $cap, in: 1...1000) {
                Text("\(cap) per account a " + period).textStyle(.body, tint: P.ink)
            }
            .accessibilityIdentifier("admin-limit-cap")
            Picker("Period", selection: $weekly) {
                Text("Per day").tag(false)
                Text("Per week").tag(true)
            }
            .pickerStyle(.segmented)
            HStack(spacing: Theme.Space.s) {
                Button("No limit") {
                    MBHaptics.play(.tick)
                    pending = PendingAction.online(title: "Remove this limit?", effect: name.lowercased() + " sells without a limit from now on. The change is logged.",
                                                   button: "Remove limit", tone: .warning, icon: "infinity") {
                        Task { if await model.setLimit(o, cap: nil, period: nil, name: name) { editing = nil } }
                    }
                }
                .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(o.cap == nil || o.featured || model.busy)
                Button("Save") {
                    MBHaptics.play(.tick)
                    let c: Int = cap
                    pending = PendingAction.online(title: "Change this limit?", effect: name.lowercased() + " sells \(c) times a " + period + " to each player from now on. The change is logged.",
                                                   button: "Save limit", tone: .warning, icon: "number") {
                        Task { if await model.setLimit(o, cap: c, period: period, name: name) { editing = nil } }
                    }
                }
                .buttonStyle(PrimaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(model.busy || (o.cap == cap && o.period == period))
                .accessibilityIdentifier("admin-limit-save")
            }
        }
        .padding(.bottom, Theme.Space.s)
    }
}
