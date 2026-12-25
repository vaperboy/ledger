import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct AtlasCoverPick: Identifiable, Hashable {
    let companyID: Int
    let product: String
    var id: String { "\(companyID).\(product)" }
}

struct AtlasCoverSheet: View {
    let pick: AtlasCoverPick
    let buy: (CoverLevel) -> BrandPayResult
    let change: (CoverLevel) -> Void
    let cancel: () -> Void
    let fitAlarms: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette
    @State private var picked: CoverLevel?

    private var summary: AtlasSummary? {
        store.summary("atlas") { (e: GameEngine) -> AtlasSummary in AtlasSummary.make(e) }
    }

    var body: some View {
        if let s = summary, let company = s.companies.first(where: { $0.id == pick.companyID }),
           let row = company.policies.first(where: { $0.id == pick.product }) {
            let cur = MBReceiptMoney.currency(s.currencyCode, store)
            content(s, company, row, cur)
        }
    }

    private func option(_ row: InsurancePolicyRow, _ level: CoverLevel) -> CoverOption? {
        row.options.first { $0.level == level }
    }

    private func level(_ row: InsurancePolicyRow) -> CoverLevel {
        picked ?? (row.isOn ? row.level : .full)
    }

    private func weekly(_ row: InsurancePolicyRow, _ level: CoverLevel) -> Double {
        if row.isOn, level == row.level { return row.weeklyPremium }
        return option(row, level)?.weeklyPremium ?? row.weeklyPremium
    }

    private func content(_ s: AtlasSummary, _ company: AtlasCompany, _ row: InsurancePolicyRow, _ cur: Currency?) -> some View {
        let chosen = level(row)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.l) {
                art(row.id)
                Text(row.blurb).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let cur {
                amounts(row, cur)
                facts(s, company, row, cur, chosen)
                effect(row, cur, chosen)
            }
            risks(company, row)
            notes(row, chosen)
            if let cur, row.id == CoverKind.theft.rawValue || row.id == CoverKind.fire.rawValue {
                alarms(company, cur)
            }
            actions(s, company, row, chosen)
        }
    }

    private func art(_ product: String) -> some View {
        let key = ArtLibrary.itemKey(group: "insurance", familyKey: product, seed: product) ?? ""
        return ArtImage(source: ArtLibrary.cellSource(.items, key), size: CGSize(width: AtlasMetrics.art, height: AtlasMetrics.art),
                        shape: .rounded(MB.Radius.slot / AtlasMetrics.art)) {
            MBIconView(AtlasRow.icon(product), size: MB.Icon.l, color: palette.look.accent)
                .frame(width: AtlasMetrics.art, height: AtlasMetrics.art)
        }
    }

    private func amounts(_ row: InsurancePolicyRow, _ cur: Currency) -> some View {
        let selection = Binding<CoverLevel>(get: { level(row) }, set: { picked = $0 })
        return MBSegmented(selection: selection, items: CoverLevel.allCases,
                           title: { (l: CoverLevel) -> String in cur.compact(option(row, l)?.amount ?? 0) },
                           style: .tabs, label: "Insured amount",
                           identifier: { (l: CoverLevel) -> String in "atlas-amount-\(l.rawValue)" })
    }

    private func facts(_ s: AtlasSummary, _ company: AtlasCompany, _ row: InsurancePolicyRow, _ cur: Currency, _ chosen: CoverLevel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            fact("Insured for up to", cur.amount(option(row, chosen)?.amount ?? row.insuredAmount))
            fact("Price a week", cur.unitPrice(weekly(row, chosen)))
            fact("You pay the first", cur.amount(row.ownShare))
            if let day = row.renewalDay { fact("Renews", AtlasSummary.dayText(day) + " " + String(GameCalendar.year(week: day / 7))) } else { fact("Renews", "A year after you buy it") }
            if let day = row.sinceDay {
                fact("In force since", AtlasSummary.dayText(day) + " " + String(GameCalendar.year(week: day / 7)))
                    .accessibilityIdentifier("atlas-since")
            }
            if !row.number.isEmpty { fact("Policy number", row.number) }
            fact("Paid from", company.name)
        }
    }

    @ViewBuilder private func risks(_ company: AtlasCompany, _ row: InsurancePolicyRow) -> some View {
        let lines: [String] = CoverKind(rawValue: row.id).flatMap { (k: CoverKind) -> [String]? in store.engine?.coverRisks(companyID: company.id, kind: k) } ?? []
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("What it answers at " + company.name).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                ForEach(lines, id: \.self) { (line: String) in effectLine(line) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("atlas-risks")
        }
    }

    private func effect(_ row: InsurancePolicyRow, _ cur: Currency, _ chosen: CoverLevel) -> some View {
        let insured: Double = option(row, chosen)?.amount ?? row.insuredAmount
        let paysUpTo: String = cur.amount(max(0, insured - row.ownShare))
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("In the game").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            effectLine("A claim pays the damage minus your share, at most " + paysUpTo + ", after the insurer checks it.")
            effectLine("Without this cover your company pays all of the damage itself.")
            effectLine("Each claim in the last two years adds 15% to a new price, up to four.")
            if let line = priceMover(row.id) { effectLine(line) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("atlas-effect")
    }

    private func effectLine(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private func priceMover(_ product: String) -> String? {
        switch CoverKind(rawValue: product) {
        case .fire?: return "Worn equipment raises a new price. Alarms and locks lower it by 10%."
        case .theft?: return "Alarms and locks lower a new price by 30%."
        case .injury?: return "Worn equipment raises a new price."
        case .claims?: return "Higher quality work lowers a new price."
        case .cyber?: return "Stronger protection and offline backups lower a new price."
        case .vehicles?, .closed?, nil: return nil
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        MBRow(title: label) { Text(value).mbText(.caption, color: MB.inkSoft) }
    }

    @ViewBuilder private func notes(_ row: InsurancePolicyRow, _ chosen: CoverLevel) -> some View {
        if chosen == .half || (row.isUnderInsured && chosen == row.level) {
            note("This amount is below what you own, so a claim pays only part.")
        }
        if row.isBlocked {
            note("Cover cannot be added or raised while a matter it would pay for is open.")
                .accessibilityIdentifier("atlas-blocked")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func alarms(_ company: AtlasCompany, _ cur: Currency) -> some View {
        if company.alarmsFitted {
            Text("Alarms and locks are fitted, so the price is lower.").mbText(.caption, color: MB.gain)
        } else {
            MBConfirmButton(title: "Fit alarms and locks, " + cur.amount(company.alarmsCost), doneTitle: "Fitted",
                            identifier: "atlas-alarms", action: fitAlarms)
        }
    }

    @ViewBuilder private func actions(_ s: AtlasSummary, _ company: AtlasCompany, _ row: InsurancePolicyRow, _ chosen: CoverLevel) -> some View {
        if row.isOn {
            if chosen != row.level {
                MBConfirmButton(title: "Change cover", doneTitle: "Changed", identifier: "atlas-change") { change(chosen) }
                    .disabled(row.isBlocked && chosen.rawValue > row.level.rawValue)
            }
            MBConfirmButton(title: "Cancel", doneTitle: "Cancelled", tone: .danger, identifier: "atlas-cancel", action: cancel)
        } else {
            BrandPayBar(total: weekly(row, chosen), currencyCode: s.currencyCode, caption: "a week from " + company.name + ", first week now",
                        holdTitle: "Buy cover", blockedReason: row.isBlocked ? "Settle the open matter first." : nil,
                        identifier: "atlas-confirm") { buy(chosen) }
        }
    }
}
