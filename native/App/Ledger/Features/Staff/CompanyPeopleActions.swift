import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct PerksSummary: ScreenSummary {
    struct Row: Equatable, Sendable, Identifiable {
        let id: String
        var name: String
        var detail: String
        var isOn: Bool
        var waits: String?
        var carRecipients: [String]
    }

    var currencyCode: String
    var total: Double
    var subtitle: String
    var rows: [Row]
    var picture: MBArtKey

    static func make(_ e: GameEngine, companyID: Int) -> PerksSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let cur = e.currency(for: co)
        let total = e.staffPerksMonthlyTotal(companyID: companyID)
        let recipients = e.companyCarRecipients(companyID: companyID).map { r -> String in
            let role = r.role == "Manager" ? "manager" : "team lead"
            guard let car = r.carName else { return "\(r.name) \u{00B7} \(role) \u{00B7} car arrives next week" }
            return "\(r.name) \u{00B7} \(role) \u{00B7} \(car), lease \(cur.compact(r.monthlyLease)) a month"
        }
        let rows: [Row] = e.staffPerkOptions.map { p in
            let on = e.staffPerkIsOn(companyID: companyID, perk: p.id)
            let start: StaffPerkStart? = e.staffPerkStart(companyID: companyID, perk: p.id)
            let waits: String? = start.flatMap { $0.coveredPeople == 0 ? PerkWords.startsWith($0, each: cur.compact($0.monthlyPerPerson)) : nil }
            return Row(id: p.id, name: p.name, detail: p.detail, isOn: on, waits: waits,
                       carRecipients: p.id == "car" && on ? recipients : [])
        }
        return PerksSummary(
            currencyCode: cur.country.currencyCode, total: total,
            subtitle: total > 0 ? "\(cur.compact(total)) a month for everyone who works here." : "A perk is for every worker and starts the moment you switch it on.",
            rows: rows,
            picture: hero(e, co))
    }
}

extension PerksSummary {
    static func hero(_ e: GameEngine, _ co: Company) -> MBArtKey {
        let trade = e.tradeInfo(companyID: co.id)
        let premises = e.state.premises(of: co)
        let squareMetres: Double = premises.squareMetres > 0 ? premises.squareMetres : (trade?.premisesM2 ?? 0)
        return TradeArt.hero(tradeID: co.type, premisesKind: premises.kind ?? trade?.premisesKind, squareMetres: squareMetres, companyID: co.id)
    }

    static func icon(_ perk: String) -> MBIcon {
        switch perk {
        case "car": return .truck
        case "gym": return .flame
        case "health": return .cross
        case "trips": return .sun
        case "lunch": return .cafe
        default: return .gift
        }
    }

    static func headline(_ preview: StaffPerksPreview) -> String {
        preview.quitChange < 0 ? "People stay longer" : "Nothing extra yet"
    }

    static func signedPercent(_ change: Double) -> String {
        let percent: Int = Int((change * 100).rounded())
        let size: String = Figures.percentPoints(Double(abs(percent)), decimals: 0)
        return percent < 0 ? "\u{2212}" + size : size
    }
}

enum PerkWords {
    static func startsWith(_ start: StaffPerkStart, each: String) -> String {
        "Matters once you \(start.onlyManagersAndLeads ? "have a manager or a team lead" : "hire someone"), then about \(each) a month for each person"
    }
}

struct TeamPageArt: View {
    var key: MBArtKey

    var body: some View {
        MBArtCover(key: key)
            .frame(height: 190)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -MB.Space.page)
            .accessibilityHidden(true)
    }
}

struct PerksPicture: View {
    var key: MBArtKey
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    static let height: CGFloat = 200
    static let lift: CGFloat = 120
    static let shade: CGFloat = 170

    var body: some View {
        MBArtCover(key: key)
            .frame(height: Self.height)
            .clipped()
            .overlay(alignment: .top) {
                LinearGradient(stops: [.init(color: palette.ground.opacity(0.92), location: 0), .init(color: palette.ground.opacity(0.8), location: 0.65),
                                       .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.shade)
            }
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -MB.Space.page)
            .padding(.top, -(type.isAccessibilitySize ? MB.Space.m : Self.lift))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct CompanyPerksPopup: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var onClose: () -> Void

    @State private var chosen: Set<String>?
    @State private var preview: StaffPerksPreview?

    var body: some View {
        let id = companyID
        if let summary = store.summary("perks.\(id)", { PerksSummary.make($0, companyID: id) }) ?? nil {
            let saved: Set<String> = Set(summary.rows.filter { $0.isOn }.map { $0.id })
            let picked: Set<String> = chosen ?? saved
            VStack(alignment: .leading, spacing: MB.Space.m) {
                PerksPicture(key: summary.picture)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(preview.map { PerksSummary.headline($0) } ?? "Perks").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Tap what everyone gets. You see the price and the effect before you say yes.")
                        .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: 0) {
                    ForEach(summary.rows) { (p: PerksSummary.Row) in
                        MBHairline()
                        row(p, picked: picked)
                    }
                }
                if let preview, let currency: Currency = store.memo("team-currency.\(id)", { (e: GameEngine) -> Currency? in e.state.company(id).map { (co: Company) -> Currency in e.currency(for: co) } }) ?? nil {
                    totals(preview, currency)
                }
                Button { save(summary, saved: saved, picked: picked) } label: { Text("Save").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(picked == saved)
                    .accessibilityIdentifier("perks-save")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: picked) { preview = store.engine?.staffPerksPreview(companyID: id, on: picked) }
        } else {
            Color.clear.onAppear { onClose() }
        }
    }

    private func row(_ p: PerksSummary.Row, picked: Set<String>) -> some View {
        let on: Bool = picked.contains(p.id)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBIconView(PerksSummary.icon(p.id), size: MB.Icon.m, color: MB.brass).frame(width: MBRowMetrics.slot)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name).mbText(.name)
                    Text(on ? p.waits ?? p.detail : p.detail).mbText(.caption, color: MB.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { on }, set: { (v: Bool) in
                    var next: Set<String> = picked
                    if v { next.insert(p.id) } else { next.remove(p.id) }
                    chosen = next
                }), label: p.name)
                    .accessibilityIdentifier("perk-" + p.id)
            }
            ForEach(Array(p.carRecipients.enumerated()), id: \.offset) { n, line in
                Text(line).mbText(.caption).mbStagger(n)
            }
        }
        .padding(.vertical, MB.Space.s)
    }

    private func totals(_ preview: StaffPerksPreview, _ currency: Currency) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { figures(preview, currency) }
            VStack(alignment: .leading, spacing: MB.Space.m) { figures(preview, currency) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbFixedWell()
    }

    @ViewBuilder private func figures(_ preview: StaffPerksPreview, _ currency: Currency) -> some View {
        figure(currency.compact(preview.monthly), "a month")
        figure(PerksSummary.signedPercent(preview.quitChange), "chance to quit")
        figure(PerksSummary.signedPercent(preview.askChange), "pay new people ask")
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure).lineLimit(1)
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func save(_ summary: PerksSummary, saved: Set<String>, picked: Set<String>) {
        var failed = false
        var lines: [String] = []
        for p in summary.rows where saved.contains(p.id) != picked.contains(p.id) {
            let r = store.act { $0.toggleStaffPerk(companyID: companyID, perk: p.id) } ?? nil
            if r == true { lines.append("\(p.name) on") } else if r == false { lines.append("\(p.name) off") } else { failed = true }
        }
        chosen = nil
        if failed {
            MBHaptics.play(.refuse)
            store.show("Not possible right now.", tone: "warn")
            return
        }
        store.show(lines.joined(separator: ", ") + ".", tone: "good")
        onClose()
    }
}
