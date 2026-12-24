import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct PriceCrowdRow: View {
    var crowd: PriceCrowd

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.xs), count: 10), spacing: MB.Space.s) {
                ForEach(0..<PriceCrowd.people, id: \.self) { (i: Int) in
                    MBIconView(.person, size: MB.Icon.m, color: i < crowd.buy ? MB.gain : (i < crowd.buy + crowd.hesitate ? MB.caution : MB.inkFaint))
                }
            }
            .animation(MBMotion.enter, value: crowd)
            HStack(spacing: MB.Space.m) {
                key("\(crowd.buy) buy", MB.gain)
                key("\(crowd.hesitate) unsure", MB.caution)
                key("\(crowd.walk) walk by", MB.inkSoft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Of \(PriceCrowd.people) people \(crowd.buy) buy, \(crowd.hesitate) are unsure and \(crowd.walk) walk by")
        .accessibilityIdentifier("item-price-crowd")
    }

    private func key(_ text: String, _ color: Color) -> some View {
        Text(text).mbText(.caption, color: color).monospacedDigit()
    }
}

struct PricePartsPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var itemID: String
    var name: String
    var price: Double
    var unitCost: Double
    var cur: Currency
    var onBack: () -> Void
    var onSource: () -> Void
    @State private var picked: Bool?

    private struct Line: Identifiable {
        var id: String
        var value: Double
        var color: Color
    }

    var body: some View {
        let source: ItemSource? = store.engine?.itemSource(companyID: companyID, itemID: itemID)
        let local: Bool = picked ?? source?.isLocal ?? false
        let parts: PriceParts? = store.engine?.priceParts(companyID: companyID, price: price, unitCost: source?.unitCost(local: local) ?? unitCost)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let parts { bar(parts) }
            if let source { sourcing(source, local, parts) }
            Button("Back to the price") { MBHaptics.play(.tick); onBack() }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("item-price-parts-back")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle("What is in \(itemAmount(price, cur))")
    }

    private func sourcing(_ s: ItemSource, _ local: Bool, _ parts: PriceParts?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(ItemSourceWords.goods(s.goodsNames)).mbText(.name)
                Text(ItemSourceWords.delivery(s, local: local)).mbText(.caption, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            MBSegmented(selection: Binding<Bool>(get: { local }, set: { (b: Bool) in picked = b }), items: [true, false],
                        title: { (b: Bool) -> String in
                            b ? "Local \(itemAmount(s.localGoodsCost, cur))" : "\(s.usualIsImport ? "Imported" : "Supplier") \(itemAmount(s.usualGoodsCost, cur))"
                        }, style: .range, label: "Where it comes from", identifier: { (b: Bool) -> String in b ? "item-source-local" : "item-source-usual" })
            if let parts {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                    Text("You keep of every sale").mbText(.body)
                    Spacer(minLength: MB.Space.s)
                    Text((parts.keep < 0 ? "\u{2212}" : "") + itemAmount(abs(parts.keep), cur)).mbText(.cardFigure, color: parts.keep < 0 ? MB.loss : MB.gain)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            Text(ItemSourceWords.effect(s, local: local)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Order it this way") { order(s, local) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("item-source-order")
        }
    }

    private func order(_ s: ItemSource, _ local: Bool) {
        guard local != s.isLocal else { MBHaptics.play(.tick); onBack(); return }
        let result: SettingResult? = store.act { (e: inout GameEngine) in e.setItemLocal(companyID: companyID, itemID: itemID, local: local) }
        guard store.settle(result, local ? "\(name) is now made with local goods." : "\(name) is back with your usual supply.", tone: "good") else { return }
        picked = nil
        onSource()
    }

    @ViewBuilder private func bar(_ p: PriceParts) -> some View {
        let lines: [Line] = [Line(id: "You keep", value: p.keep, color: p.keep < 0 ? MB.loss : MB.gain), Line(id: "Materials", value: p.materials, color: MB.brass),
                             Line(id: "Staff", value: p.staff, color: MB.caution), Line(id: "Rent", value: p.rent, color: MB.inkSoft),
                             Line(id: "Other costs", value: p.running, color: MB.inkFaint), Line(id: "Tax", value: p.tax, color: MB.hairStrong)]
            .filter { p.hasWeek || $0.id == "You keep" || $0.id == "Materials" }
        let total: Double = lines.reduce(0) { $0 + max(0, $1.value) }
        GeometryReader { (g: GeometryProxy) in
            HStack(spacing: MB.Space.xxs) {
                ForEach(lines.filter { $0.value > 0 }) { (l: Line) in
                    Rectangle().fill(l.color).frame(width: total > 0 ? max(2, (g.size.width - MB.Space.l) * l.value / total) : 0)
                }
            }
        }
        .frame(height: 14)
        .clipShape(Capsule())
        .accessibilityHidden(true)
        VStack(spacing: 0) {
            ForEach(lines) { (l: Line) in
                HStack(spacing: MB.Space.s) {
                    Circle().fill(l.color).frame(width: 8, height: 8)
                    Text(l.id).mbText(.body)
                    Spacer(minLength: MB.Space.s)
                    Text(l.value < 0 ? "\u{2212}" + itemAmount(-l.value, cur) : itemAmount(l.value, cur)).mbText(.rowFigure).monospacedDigit()
                }
                .frame(minHeight: MB.Space.touch)
                .accessibilityElement(children: .combine)
                MBHairline()
            }
        }
        Text(p.hasWeek ? "Shared out from last week's costs." : "Staff, rent and tax show after the first week.")
            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }
}

struct PriceMenuPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var cur: Currency
    var onBack: () -> Void
    var onClose: () -> Void
    @State private var tier = ""
    @State private var rows: [MenuItemView] = []

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBSegmented(selection: $tier, items: PriceTier.allCases.map(\.rawValue), title: { (t: String) -> String in PriceTier(rawValue: t)?.title ?? t },
                        style: .tabs, label: "All prices", identifier: { (t: String) -> String in "price-menu-" + t })
            LazyVStack(spacing: 0) {
                ForEach(rows) { (r: MenuItemView) in
                    HStack(spacing: MB.Space.s) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(r.name).mbText(.name)
                            Text("\(ItemPriceWords.units(r.units)) a week").mbText(.caption, color: MB.inkSoft)
                        }
                        Spacer(minLength: MB.Space.s)
                        Text(itemAmount(r.price, cur)).mbText(.rowFigure).monospacedDigit()
                    }
                    .frame(minHeight: MB.Space.touch)
                    .accessibilityElement(children: .combine)
                    MBHairline()
                }
            }
            HStack {
                Text("Profit a week before other costs").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBRollingFigure(value: rows.reduce(0) { $0 + $1.profit }, currency: cur, role: .rowFigure, kind: .change, feedback: false)
            }
            Button("Back to one price") { MBHaptics.play(.tick); onBack() }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("price-menu-back")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle("All prices")
        .mbSheetFooter {
            Button("Save all prices") { save() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(tier.isEmpty)
                .accessibilityIdentifier("price-menu-save")
        }
        .task(id: tier) { await load() }
    }

    private func load() async {
        guard let e = store.engine else { return }
        let cid: Int = companyID
        let chosen: PriceTier? = PriceTier(rawValue: tier)
        let made: [MenuItemView] = await Task.detached(priority: .userInitiated) { e.menuPrices(companyID: cid, tier: chosen) }.value
        if !Task.isCancelled { withAnimation(MBMotion.enter) { rows = made } }
    }

    private func save() {
        let cid: Int = companyID
        let prices: [String: Double] = Dictionary(rows.map { ($0.id, $0.price) }, uniquingKeysWith: { a, _ in a })
        let refused: [String]? = store.act { (e: inout GameEngine) -> [String] in e.setMenuPrices(companyID: cid, prices: prices) }
        if let why = refused?.first { store.show(why, tone: "warn"); return }
        store.saved("prices saved")
        onClose()
    }
}
