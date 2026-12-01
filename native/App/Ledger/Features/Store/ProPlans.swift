import SwiftUI
import Simulation

struct ProPlansView: View {
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    @State private var pick: Plan?
    @Environment(\.openURL) private var openURL

    /// The plan cards, the gold packs and the small print are shown in separate parts of the Store.
    enum Part { case offers, packs, legal }
    private let part: Part

    init(part: Part = .offers) { self.part = part }

    /// A plan tile opens its options, with the renewal terms beside every subscription.
    enum Plan: String, Identifiable { case plus, pro, founder; var id: String { rawValue } }

    var body: some View {
        Group {
            switch part {
            case .offers: offers
            case .packs: packs
            case .legal: legal
            }
        }
        .mbSheet(item: $pick, detent: .full) { (p: Plan) in sheet(p) }
    }

    /// The dearest plan full width, the other two side by side under it.
    private var offers: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Ledger plans", tint: StoreColors.violet).padding(.top, Theme.Space.s)
            tile(.founder, wide: true)
            HStack(spacing: Theme.Space.s) {
                tile(.plus, wide: false)
                tile(.pro, wide: false)
            }
        }
        .padding(.horizontal, Theme.Space.m)
    }

    private var legal: some View {
        HStack {
            Button { Task { await purchases.restore() } } label: { Text("Restore purchases") }
                .buttonStyle(PlainTextButtonStyle(tint: Theme.ivoryMuted))
                .disabled(purchases.isBusy)
                .accessibilityIdentifier("plans-restore")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.m)
    }

    // MARK: Tiles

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
        case .plus: return ent.isPlus ? "ACTIVE" : (ent.snapshot.owned.contains(.proYearly) ? "INCLUDED" : nil)
        case .pro: return ent.ownsPro ? "OWNED" : nil
        case .founder: return ent.isFounder ? "OWNED" : nil
        }
    }

    private var founderOnSale: Bool { PlanPerks.founderOnSale(season: season.pass.seasonNumber) }

    /// What the yellow side of the tile's bar says: the price to start, or how the plan stands.
    private func bar(_ p: Plan) -> String {
        if let owned = owned(p) { return owned }
        switch p {
        case .plus:
            // The billed price is shown next to the trial, never left to the caption.
            if purchases.trialEligible, let price = purchases.price(.plan(.plusYearly)) { return "TRY FREE · " + price + "/YR" }
            if purchases.trialEligible { return "TRY FREE" }
            return purchases.price(.plan(.plusYearly)).map { (x: String) -> String in x + " / year" } ?? "OPTIONS"
        case .pro: return purchases.price(.plan(.pro)) ?? "OPTIONS"
        case .founder: return founderOnSale ? (purchases.price(.plan(.founder)) ?? "OPTIONS") : "ENDED"
        }
    }

    private func art(_ p: Plan) -> String { "offer." + p.rawValue }

    private func tint(_ p: Plan) -> Color {
        switch p {
        case .plus: return StoreColors.blue
        case .pro: return StoreColors.purple
        case .founder: return StoreColors.orange
        }
    }

    private func tile(_ p: Plan, wide: Bool) -> some View {
        let pictureSource: ArtSource? = StoreArt.source(art(p))
        return Button { MBHaptics.play(.tick); pick = p } label: {
            StoreTile(title: title(p), fact: fact(p), tag: owned(p), tagTint: StoreColors.green, tint: tint(p), height: wide ? 210 : 190,
                      fills: pictureSource != nil, ring: wide && owned(p) == nil, wide: wide, barHeight: wide ? 44 : 36) {
                if let pictureSource { StoreFill(source: pictureSource) }
            } price: {
                StorePriceLabel(text: bar(p), minHeight: wide ? 44 : 36).opacity(owned(p) == nil ? 1 : 0.6)
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title(p) + ", " + fact(p))
        .accessibilityIdentifier("plan-" + p.rawValue)
    }

    // MARK: Options

    private func line(_ p: Plan) -> String {
        switch p {
        case .plus: return "The Battle Pass premium track every season, a small profile flair, a profile icon, three save slots and no ads."
        case .pro: return "A big gold bundle, \(StoreText.gold(GoldPrices.proBundleGold)), worth about 10 loot boxes, an exclusive profile icon that cannot be traded, three save slots and no ads."
        case .founder: return "The top tier: \(StoreText.gold(GoldPrices.founderBundleGold)), a Founder flair, an exclusive pack of profile pictures and company logos, and the Season 1 Battle Pass with \(GoldPrices.founderPassTiers) tiers unlocked. Season 1 only, bought once."
        }
    }

    private func perks(_ p: Plan) -> [String] {
        switch p {
        case .plus: return ["The Battle Pass premium track every season", "A small profile flair and a profile icon", "Three save slots", "No ads"]
        case .pro: return [StoreText.gold(GoldPrices.proBundleGold) + ", worth about 10 loot boxes", "An exclusive profile icon that cannot be traded", "Three save slots", "No ads"]
        case .founder: return [StoreText.gold(GoldPrices.founderBundleGold), "A Founder flair", "An exclusive pack of profile pictures and company logos", "The Season 1 Battle Pass with \(GoldPrices.founderPassTiers) tiers unlocked", "Season 1 only, bought once"]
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
            } else if ent.snapshot.owned.contains(.proYearly) {
                Text("Included with your Pro subscription.").textStyle(.caption)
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
                Text("You own Ledger Pro.").textStyle(.caption)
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
                Text("You own the Founder's Edition.").textStyle(.caption)
            } else if founderOnSale {
                optionRow("Founder's Edition", "Pay once, Season 1 only") {
                    StoreAppStoreButton(item: .plan(.founder), title: purchases.price(.plan(.founder)).map { (x: String) -> String in "Buy \u{00B7} " + x } ?? "Buy", identifier: "plan-" + LedgerProduct.founder.rawValue, style: .regular)
                }
            } else {
                Text("No longer on sale.").textStyle(.caption)
            }
        }
    }

    /// Renewal terms and the legal links, shown directly under each subscription option.
    private var subscriptionTerms: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
            Text("Renews automatically at the price shown unless cancelled at least 24 hours before the period ends. Your Apple ID is charged within 24 hours before renewal. Manage or cancel in your App Store account settings.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.Space.l) {
                Button("Terms") { openURL(LedgerLinks.terms) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                Button("Privacy") { openURL(LedgerLinks.privacy) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        }
        .accessibilityIdentifier("plans-disclosure")
    }

    private func optionRow<Action: View>(_ title: String, _ note: String, @ViewBuilder button: () -> Action) -> some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).textStyle(.headline)
                if !note.isEmpty { Text(note).textStyle(.caption, tint: Theme.accent).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: Theme.Space.s)
            button()
        }
    }

    @ViewBuilder private var plusManage: some View {
        Button { MBHaptics.play(.tick); Task { await ent.manageSubscription() } } label: {
            Text(ent.plusRenews.map { "Renews \($0.formatted(date: .abbreviated, time: .omitted)). Manage or cancel" } ?? "Manage or cancel")
                .textStyle(.caption, tint: Theme.accent, weight: .semibold).frame(minHeight: 44, alignment: .leading)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("plans-manage")
    }

    /// With a trial the button names what is billed after it; without one it is plain "Subscribe" and the button adds the price.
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

    private var packs: some View {
        let first: Bool = !session.state.firstPurchaseDone
        let best: String? = StorePurchase.bestPack?.id
        let popular: String? = StorePurchase.popularPack?.id
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 2)
        // The biggest pack full width on top, the others two to a row under it.
        let sorted: [GoldPack] = GoldStore.packs.sorted { (a: GoldPack, b: GoldPack) -> Bool in a.gold > b.gold }
        let lead: GoldPack? = sorted.count % 2 == 1 ? sorted.first : nil
        let rest: [GoldPack] = lead == nil ? sorted : Array(sorted.dropFirst())
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: first ? "Gold \u{00B7} first pack bonus" : "Gold", tint: StoreColors.red)
            if let lead {
                PackTile(pack: lead, first: first, best: lead.id == best, popular: lead.id == popular, wide: true)
                    .padding(.horizontal, Theme.Space.m)
            }
            LazyVGrid(columns: columns, spacing: Theme.Space.s) {
                ForEach(rest) { (pack: GoldPack) in
                    PackTile(pack: pack, first: first, best: pack.id == best, popular: pack.id == popular)
                }
            }
            .padding(.horizontal, Theme.Space.m)
            if let problem = purchases.catalogError {
                MBEmptyState(drawing: .error, title: problem, actionTitle: "Try again", action: { Task { await purchases.loadProducts() } }, kind: .error)
                    .padding(.horizontal, Theme.Space.m)
            }
        }
    }
}
