import SwiftUI
import GameCore
import Countries
import Simulation

struct FoundingTotalCard: View {
    var plan: NewCompanyPlan
    var currency: Currency
    var name: String
    var what: String
    var tradeID: String
    var hue: String
    var monthly: Double?
    var papers: [SignedPaper]
    var signature: SignatureInk
    var onDetails: () -> Void
    var onPapers: () -> Void

    static let stampRoom: CGFloat = 112
    static let stampHeight: CGFloat = 76

    static func plenty(_ plan: NewCompanyPlan) -> Bool {
        (plan.firstRun?.cashAfter ?? plan.accountsAfter) >= max(1, plan.personalReserve) * 3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            heading
            line("You pay now", plan.payToday)
            if let monthly { line("Costs each month about", monthly) }
            FoundingFigure(label: "Left in your account", amount: plan.firstRun?.cashAfter ?? plan.accountsAfter, currency: currency, word: Self.plenty(plan) ? "plenty" : nil)
            warnings
            row(plan.estimate.shareCapital > 0 ? "\(currency.amount(plan.estimate.shareCapital)) of it is still yours" : "All price details",
                "Profit is taxed once. Tap for all price details.", id: "founding-details", action: onDetails)
            if let first = papers.first {
                row(papers.count == 1 ? "Free: \(first.name)" : "\(papers.count) free papers", "Sent together with your signature", id: "founding-papers", action: onPapers)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MBLandShape.paper, style: .continuous).fill(MBPaperTone.sheet).mbPaperShadow())
        .overlay(alignment: .topTrailing) {
            if signature.isReal {
                VStack(spacing: MB.Space.xxs) {
                    PaperStamp()
                    Text("Signed today").mbFace(12, 500, MB.inkSoft)
                }
                .padding(.trailing, MB.Space.s)
                .allowsHitTesting(false)
            }
        }
        .mbPhoneStyle(MBAppLook.contractPaper)
    }

    private var heading: some View {
        HStack(spacing: MB.Space.m) {
            LogoTile(logoID: "", tradeID: tradeID, hue: hue, mark: "", size: 44)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(name).mbFace(22, 700, MB.ink, .title)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(what).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.trailing, signature.isReal ? Self.stampRoom : 0)
        .frame(minHeight: signature.isReal ? Self.stampHeight : nil, alignment: .topLeading)
    }

    @ViewBuilder private var warnings: some View {
        if let refusal = plan.firstRun?.refusal {
            warning(refusal)
        } else if plan.shortfall > 0 {
            warning("Short by \(currency.amount(plan.shortfall)). The business opens when the money is there.")
        } else if plan.firstRun == nil && !plan.keepsReserve {
            warning("That is less than the \(currency.amount(plan.personalReserve)) you should keep for yourself.")
        }
    }

    private func line(_ label: String, _ amount: Double) -> some View {
        FoundingFigure(label: label, amount: amount, currency: currency)
    }

    private func row(_ title: String, _ detail: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBRow(title: title, subtitle: detail, chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func warning(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
    }
}

struct FoundingSignStrip: View {
    @Binding var signature: SignatureInk

    var body: some View {
        MBSignaturePad(ink: $signature)
            .overlay(alignment: .top) { signingLine }
            .coachAnchor(.foundSign, enabled: !signature.isReal)
            .padding(MB.Space.s)
            .background(RoundedRectangle(cornerRadius: MBLandShape.paper, style: .continuous).fill(MBPaperTone.sheet).mbPaperShadow())
            .mbPhoneStyle(MBAppLook.contractPaper)
    }

    private var signingLine: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Rectangle().fill(MBPaperTone.rule).frame(height: MB.Stroke.hair)
            Text("Sign here").mbFace(12, 500, MB.inkSoft)
        }
        .padding(.horizontal, MB.Space.l)
        .frame(height: MBSignaturePad.height - MB.Space.s, alignment: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct FoundingInAll: View {
    var plan: NewCompanyPlan
    var currency: Currency

    var body: some View {
        FoundingFigure(label: "It costs in all", amount: plan.price, currency: currency)
            .accessibilityIdentifier("founding-price")
    }
}
