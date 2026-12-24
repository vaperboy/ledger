import SwiftUI
import Simulation

struct ProPlansView: View {
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    @State private var pick: Plan?
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var type

    enum Plan: String, Identifiable { case plus, pro, founder; var id: String { rawValue } }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreShelfTitle(title: "Ledger plans")
            row(.founder, art: 148)
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.s))) {
                row(.plus, art: 112)
                row(.pro, art: 112)
            }
        }
        .mbSheet(item: $pick, detent: .full) { (p: Plan) in sheet(p) }
    }

    private func title(_ p: Plan) -> String {
        switch p {
        case .plus: return "Ledger Plus"
        case .pro: return "Ledger Pro"
        case .founder: return "Founder's Edition"
        }
    }

    private func fact(_ p: Plan) -> String {
        switch p {
        case .plus: return "Premium pass every season"
        case .pro: return "+" + GoldPrices.proBundleGold.formatted() + " gold"
        case .founder: return founderOnSale ? "Season 1 only" : "No longer on sale"
        }
    }

    private func owned(_ p: Plan) -> String? {
        switch p {
        case .plus: return ent.isPlus ? "Active" : nil
        case .pro: return ent.ownsPro ? "Owned" : nil
        case .founder: return ent.isFounder ? "Owned" : nil
        }
    }

    private var founderOnSale: Bool { PlanPerks.founderOnSale(season: season.pass.seasonNumber) }

    private func bar(_ p: Plan) -> String {
        if let owned = owned(p) { return owned }
        switch p {
        case .plus:
            if purchases.trialEligible, let price = purchases.price(.plan(.plusYearly)) { return "Try free, then " + price + " a year" }
            if purchases.trialEligible { return "Try free" }
            return purchases.price(.plan(.plusYearly)).map { (x: String) -> String in x + " a year" } ?? "See options"
        case .pro: return purchases.price(.plan(.pro)) ?? "See options"
        case .founder: return founderOnSale ? (purchases.price(.plan(.founder)) ?? "See options") : "Ended"
        }
    }

    private func art(_ p: Plan) -> String { "offer." + p.rawValue }

    private func row(_ p: Plan, art height: CGFloat) -> some View {
        Button { MBHaptics.play(.tick); pick = p } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .overlay { MBArt(.file(art(p)), contentMode: .fill) }
                    .clipped()
                    .mbSheen(cornerRadius: .zero)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title(p)).storeText(.name)
                    Text(fact(p)).storeText(.note, MBStoreTone.soft)
                    Text(bar(p)).storeText(.name, MBStoreTone.gold)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(MB.Space.m)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .storeTile(edge: MBStoreTone.planRay.opacity(0.45))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title(p) + ", " + fact(p) + ", " + bar(p))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("plan-" + p.rawValue)
    }

    private func perks(_ p: Plan) -> [String] {
        switch p {
        case .plus: return ["The Season Pass premium track every season", "A small profile flair and a profile icon", "No ads"]
        case .pro: return [StoreText.gold(GoldPrices.proBundleGold), "An exclusive profile icon that cannot be traded", "No ads"]
        case .founder: return [StoreText.gold(GoldPrices.founderBundleGold), "A Founder flair", "An exclusive pack of profile pictures and company logos", "The Season 1 pass with \(GoldPrices.founderPassTiers) tiers unlocked", "Season 1 only, bought once"]
        }
    }

    private func sheet(_ p: Plan) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBPictureBand(art: .file(art(p)), kind: title(p), height: 160)
            VStack(spacing: 0) {
                ForEach(perks(p), id: \.self) { (perk: String) in
                    MBRow(title: perk, leading: { MBIconView(.check, size: 16, color: MB.gain) }, trailing: { EmptyView() })
                }
            }
            options(p)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(title(p))
    }

    @ViewBuilder private func options(_ p: Plan) -> some View {
        switch p {
        case .plus:
            if ent.isPlus {
                plusManage
            } else {
                optionRow("Yearly", plusYearlyNote) {
                    StoreAppStoreButton(item: .plan(.plusYearly), title: plusYearlyButton, identifier: "plan-" + LedgerProduct.plusYearly.rawValue, style: .regular)
                }
                optionRow("Monthly", "") {
                    StoreAppStoreButton(item: .plan(.plusMonthly), title: purchases.price(.plan(.plusMonthly)).map { (x: String) -> String in "Subscribe \u{00B7} " + x + " a month" } ?? "Subscribe", identifier: "plan-" + LedgerProduct.plusMonthly.rawValue, style: .regular)
                }
                subscriptionTerms
            }
        case .pro:
            if ent.ownsPro {
                Text("You own Ledger Pro.").mbText(.caption)
            } else {
                optionRow("One-time purchase", "Pay once, yours for good") {
                    StoreAppStoreButton(item: .plan(.pro), title: purchases.price(.plan(.pro)).map { (x: String) -> String in "Buy \u{00B7} " + x } ?? "Buy", identifier: "plan-" + LedgerProduct.pro.rawValue, style: .regular)
                }
                if !ent.isPlus {
                    optionRow("Subscription", "Renews every year until you cancel") {
                        StoreAppStoreButton(item: .plan(.proYearly), title: purchases.price(.plan(.proYearly)).map { (x: String) -> String in "Subscribe \u{00B7} " + x + " a year" } ?? "Subscribe", identifier: "plan-" + LedgerProduct.proYearly.rawValue, style: .regular)
                    }
                    subscriptionTerms
                }
            }
        case .founder:
            if ent.isFounder {
                Text("You own the Founder's Edition.").mbText(.caption)
            } else if founderOnSale {
                optionRow("Founder's Edition", "Pay once, Season 1 only") {
                    StoreAppStoreButton(item: .plan(.founder), title: purchases.price(.plan(.founder)).map { (x: String) -> String in "Buy \u{00B7} " + x } ?? "Buy", identifier: "plan-" + LedgerProduct.founder.rawValue, style: .regular)
                }
            } else {
                Text("No longer on sale.").mbText(.caption)
            }
        }
    }

    private var subscriptionTerms: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("Renews automatically at the price shown unless cancelled at least 24 hours before the period ends. Your Apple ID is charged within 24 hours before renewal. Manage or cancel in your App Store account settings.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.l) {
                Button("Terms") { openURL(LedgerLinks.terms) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                Button("Privacy") { openURL(LedgerLinks.privacy) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        }
        .accessibilityIdentifier("plans-disclosure")
    }

    private func optionRow<Action: View>(_ title: String, _ note: String, @ViewBuilder button: () -> Action) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name)
                if !note.isEmpty { Text(note).mbText(.caption, color: MB.brass).fixedSize(horizontal: false, vertical: true) }
            }
            button()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var plusManage: some View {
        Button { MBHaptics.play(.tick); Task { await ent.manageSubscription() } } label: {
            Text(ent.plusRenews.map { "Renews \($0.formatted(date: .abbreviated, time: .omitted)). Manage or cancel" } ?? "Manage or cancel")
                .mbText(.caption, color: MB.brass).frame(minHeight: 44, alignment: .leading)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("plans-manage")
    }

    private var plusYearlyButton: String {
        guard purchases.trialEligible else { return "Subscribe" }
        guard let price = purchases.price(.plan(.plusYearly)) else { return "Try free" }
        return "Try free, then " + price + "/year"
    }

    private var plusYearlyNote: String {
        let price: String = purchases.price(.plan(.plusYearly)) ?? ""
        if price.isEmpty { return "" }
        if purchases.trialEligible, let trial = purchases.trialLength(.plusYearly) { return "\(trial) free, then \(price) a year" }
        let saving: String = purchases.yearlySaving
        return price + " a year" + (saving.isEmpty ? "" : ", " + saving.lowercased() + " against monthly")
    }
}
