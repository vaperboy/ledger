import SwiftUI
import Countries
import Businesses

struct AtlasClaimsPage: View {
    let summary: AtlasSummary
    let currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            total
            ForEach(summary.openClaims) { (c: InsuranceClaim) in open(c) }
            if !summary.paidClaims.isEmpty { earlier }
            if summary.claims.isEmpty {
                MBEmptyState.nothingYet(title: "No claims yet. Damage you are insured for shows up here.")
                    .frame(maxWidth: .infinity, minHeight: 240)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("atlas-claims")
    }

    private var total: some View {
        let count = summary.claims.count
        let open = summary.openClaims.count
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            AtlasTitle(text: currency.amount(summary.paidThisYear), size: AtlasMetrics.headline)
            Text("Paid to you this year").mbText(.body, color: MB.inkSoft)
            if count > 0 {
                Text("\(count) \(count == 1 ? "claim" : "claims"), \(open) still open").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("atlas-claims-total")
    }

    private func open(_ c: InsuranceClaim) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AtlasClaimCard(claim: c, today: summary.today, currency: currency)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Damage \(currency.compact(c.damage)), you pay \(currency.compact(c.yourPart)).")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if c.reducedByInsurer {
                    note("The insurer is paying only part of this claim.")
                }
                if c.advanced > 0 {
                    note("\(currency.compact(c.advanced)) was paid early to keep your account above zero.")
                }
                MBStepTrack(steps: steps(c))
                    .padding(.top, MB.Space.xs)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("atlas-claim-\(c.id)")
    }

    private func note(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
    }

    private func steps(_ c: InsuranceClaim) -> [MBStep] {
        let stage = c.stage(on: summary.today).rawValue
        return [
            MBStep(title: "Reported", detail: AtlasSummary.dayText(c.filed), isDone: true),
            MBStep(title: "Checked by the insurer", detail: AtlasSummary.dayText(c.checkedDay), isDone: stage >= ClaimStage.checked.rawValue),
            MBStep(title: "Approved, " + currency.compact(c.approved), detail: AtlasSummary.dayText(c.approvedDay), isDone: stage >= ClaimStage.approved.rawValue),
            MBStep(title: "Paid to your account", detail: "about " + AtlasSummary.dayText(c.due), isDone: false),
        ]
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AtlasTitle(text: "Earlier claims", size: AtlasMetrics.heading)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(summary.paidClaims) { (c: InsuranceClaim) in
                    AtlasRow(icon: AtlasRow.icon(c.product), filled: false, title: c.title,
                             detail: "\(c.place) \u{00B7} Paid \(AtlasSummary.dayText(c.paidDay ?? c.due))" + (c.reducedByInsurer ? ", only part of it" : ""),
                             trailing: currency.compact(c.approved), trailingNote: nil)
                }
            }
        }
    }
}
