import SwiftUI
import Simulation

struct ProPlansView: View {
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared

    typealias Plan = StorePlan

    private var club: ClubPiece? { SupporterClub.current() }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            row(.plus)
            row(.pro)
            row(.founder)
            if let club { clubRow(club) }
        }
    }

    private func clubRow(_ piece: ClubPiece) -> some View {
        let next: ClubPiece? = ent.hasPlusPerks ? SupporterClub.next() : nil
        let fact: String = ent.hasPlusPerks ? "Yours to keep." : "Yours to keep with Magnate Plus."
        let early: String? = next.map { (p: ClubPiece) -> String in "Next month: " + p.item.item.title }
        return Button { MBHaptics.play(.tick); purchases.page = .plan(.plus) } label: {
            HStack(spacing: MB.Space.m) {
                FlairMark(reward: piece.item.item, size: 56)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Supporter club").storeText(.note, MBStoreTone.soft)
                    Text(piece.item.item.title).storeText(.name)
                    Text(fact).storeText(.note, MBStoreTone.soft)
                    if let early { Text(early).storeText(.note, MBStoreTone.gold) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let next { FlairMark(reward: next.item.item, size: 34, glows: false) }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .storeTile(edge: MBStoreTone.planRay.opacity(0.45))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["Supporter club", piece.item.item.title, fact, early ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-club")
    }

    private func title(_ p: Plan) -> String { p.title }

    private func fact(_ p: Plan) -> String {
        switch p {
        case .plus: return "No ads, " + GoldPrices.plusMonthlyGold.whole + " gold a month"
        case .pro: return "Plus for life and " + GoldPrices.proBundleGold.whole + " gold"
        case .founder: return founderOnSale ? "Season 1 only, " + GoldPrices.founderBundleGold.whole + " gold" : "No longer on sale"
        }
    }

    private func owned(_ p: Plan) -> String? {
        switch p {
        case .plus: return ent.isPlus ? "Active" : (ent.ownsPro ? "Included" : nil)
        case .pro: return ent.ownsPro ? "Owned" : nil
        case .founder: return ent.isFounder ? "Owned" : nil
        }
    }

    private var founderOnSale: Bool { PlanPerks.founderOnSale(season: season.pass.seasonNumber) }

    private func price(_ p: Plan) -> (value: String, per: String) {
        if let owned = owned(p) { return (owned, "") }
        switch p {
        case .plus: return purchases.price(.plan(.plusMonthly)).map { (x: String) -> (value: String, per: String) in (x, "a month") } ?? ("See options", "")
        case .pro: return purchases.price(.plan(.pro)).map { (x: String) -> (value: String, per: String) in (x, "once") } ?? ("See options", "")
        case .founder:
            guard founderOnSale else { return ("Ended", "") }
            return purchases.price(.plan(.founder)).map { (x: String) -> (value: String, per: String) in (x, "once") } ?? ("See options", "")
        }
    }

    private func row(_ p: Plan) -> some View {
        let shown: (value: String, per: String) = price(p)
        return StorePlanRow(art: p.art, title: title(p), fact: fact(p), price: shown.value, per: shown.per, identifier: "plan-" + p.rawValue) {
            purchases.page = .plan(p)
        }
    }
}

struct StorePlanRow: View {
    var art: String
    var title: String
    var fact: String
    var price: String
    var per: String
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            HStack(spacing: MB.Space.m) {
                Color.clear
                    .frame(width: 56, height: 56)
                    .overlay { MBArt(.file(art), contentMode: .fill) }
                    .clipShape(RoundedRectangle(cornerRadius: MBStoreTone.tileRadius, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).storeText(.name)
                    Text(fact).storeText(.note, MBStoreTone.soft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.xs)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(price).storeText(.name).lineLimit(1).minimumScaleFactor(0.7)
                    if !per.isEmpty { Text(per).storeText(.note, MBStoreTone.soft) }
                }
            }
            .padding(.vertical, MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, fact, price, per].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }
}

extension StorePlan {
    var title: String {
        switch self {
        case .plus: return "Magnate Plus"
        case .pro: return "Plus for life"
        case .founder: return "Founder's Edition"
        }
    }

    var art: String { "offer." + rawValue }

    var worn: SeasonReward? {
        self == .plus ? SupporterClub.current()?.item.item : nil
    }
}

struct PlanOptions: View {
    var plan: StorePlan
    var full = false
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.openURL) private var openURL
    @ObservedObject private var season = SeasonModel.shared
    @State private var yearly = true

    private typealias Plan = StorePlan
    private var founderOnSale: Bool { PlanPerks.founderOnSale(season: season.pass.seasonNumber) }

    var body: some View {
        if let overlap { overlapNote(overlap) }
        options(plan)
    }

    private var overlap: PlanOverlap? {
        switch plan {
        case .plus: return PlanOverlap.buyingPlus(ent.effective, now: ent.now)
        case .pro: return PlanOverlap.buyingPro(ent.effective, now: ent.now)
        case .founder: return nil
        }
    }

    private func overlapNote(_ overlap: PlanOverlap) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(overlap.note).mbText(.caption, color: MB.brass).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("plans-overlap")
            if overlap.canManage {
                Button("Manage subscriptions") { Task { await ent.manageSubscription() } }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("plans-overlap-manage")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func perks(_ p: StorePlan) -> [String] {
        let monthly: String = StoreText.gold(GoldPrices.plusMonthlyGold) + " every month"
        switch p {
        case .plus:
            return ["No ads", "The Season Pass premium track every season", monthly, "A Plus flair and a profile icon",
                    "A new club flair every month, yours to keep", "An early look at next month's flair", "Once a week, double your weekly grant without an ad"]
        case .pro:
            return ["Everything Magnate Plus gives, for good: no ads, the premium pass every season, " + monthly + ", the Plus flair and a new club flair every month",
                    StoreText.gold(GoldPrices.proBundleGold) + " at once", "The gilded profile icon"]
        case .founder:
            var out: [String] = ["Plus for life: no ads, the premium pass every season, " + monthly + " and a new club flair every month",
                                 StoreText.gold(GoldPrices.founderBundleGold) + " at once", "A Founder flair and the Plus flair", "Your name on the Founders' wall on the map",
                                 "An exclusive pack of profile pictures and company logos", "The gilded profile icon",
                                 "The Season 1 pass with \(GoldPrices.founderPassTiers) tiers unlocked"]
            if GoldCosmetics.cosmetic(PlanPerks.founderStyle) != nil { out.append("A building style only Founders have") }
            if GoldCosmetics.cosmetic(PlanPerks.founderCard) != nil { out.append("A bank card only Founders have") }
            out.append("Season 1 only, bought once")
            return out
        }
    }

    @ViewBuilder private func options(_ p: Plan) -> some View {
        switch p {
        case .plus:
            if ent.isPlus {
                plusManage
            } else if ent.ownsPro {
                Text("Included in your Plus for life.").mbText(.caption)
            } else {
                if full { freeHeadline }
                MBSegmented(selection: $yearly, items: [true, false], title: periodTitle, style: .tabs, label: "How often you pay", identifier: { (y: Bool) -> String in y ? "plan-period-yearly" : "plan-period-monthly" })
                if full {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        ForEach(Self.checks, id: \.self) { (line: String) in PurchaseGain(text: line) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    StoreAppStoreButton(item: .plan(yearly ? .plusYearly : .plusMonthly), title: startTitle,
                                        identifier: "plan-" + (yearly ? LedgerProduct.plusYearly : LedgerProduct.plusMonthly).rawValue, style: .gold, buysNow: true)
                } else if yearly {
                    optionRow("Yearly", plusYearlyNote) {
                        StoreAppStoreButton(item: .plan(.plusYearly), title: plusYearlyButton, identifier: "plan-" + LedgerProduct.plusYearly.rawValue, style: .regular, buysNow: true)
                    }
                } else {
                    optionRow("Monthly", plusMonthlyNote) {
                        StoreAppStoreButton(item: .plan(.plusMonthly), title: purchases.price(.plan(.plusMonthly)).map { (x: String) -> String in "Subscribe \u{00B7} " + x + " a month" } ?? "Subscribe", identifier: "plan-" + LedgerProduct.plusMonthly.rawValue, style: .regular, buysNow: true)
                    }
                }
                subscriptionTerms
            }
        case .pro:
            if ent.ownsPro {
                Text("You have Plus for life.").mbText(.caption)
                if ent.isPlus { plusManage }
            } else {
                optionRow("One-time purchase", "Pay once, yours for good") {
                    StoreAppStoreButton(item: .plan(.pro), title: purchases.price(.plan(.pro)).map { (x: String) -> String in "Buy \u{00B7} " + x } ?? "Buy", identifier: "plan-" + LedgerProduct.pro.rawValue, style: .regular, buysNow: true)
                }
            }
        case .founder:
            if ent.isFounder {
                Text("You own the Founder's Edition.").mbText(.caption)
            } else if founderOnSale {
                optionRow("Founder's Edition", "Pay once, Season 1 only") {
                    StoreAppStoreButton(item: .plan(.founder), title: purchases.price(.plan(.founder)).map { (x: String) -> String in "Buy \u{00B7} " + x } ?? "Buy", identifier: "plan-" + LedgerProduct.founder.rawValue, style: .regular, buysNow: true)
                }
            } else {
                Text("No longer on sale.").mbText(.caption)
            }
        }
    }

    static var checks: [String] {
        ["No ads", StoreText.gold(GoldPrices.plusMonthlyGold) + " every month", "Every reward in the pass, each season",
         "A club flair each month, yours to keep", "The Plus flair and a profile icon", "An early look at next month's flair",
         "Once a week, double your weekly grant without an ad"]
    }

    private var trialWords: String? {
        guard purchases.trialEligible, let length = purchases.trialLength(yearly ? .plusYearly : .plusMonthly) else { return nil }
        return length.hasPrefix("1 ") ? String(length.dropFirst(2)) : length
    }

    private var startTitle: String { trialWords.map { "Start the free " + $0 } ?? "Subscribe" }

    private var freeHeadline: some View {
        let price: String? = purchases.price(.plan(yearly ? .plusYearly : .plusMonthly))
        let per: String = yearly ? " a year" : " a month"
        let line: String = price.map { (x: String) -> String in (trialWords == nil ? x : "Then " + x) + per + ". Stop whenever you like." } ?? ""
        return StoreHeadline(title: trialWords.map { "The first " + $0 + " is free" } ?? "Magnate Plus", line: line)
    }

    private func periodTitle(_ y: Bool) -> String {
        let name: String = y ? "Yearly" : "Monthly"
        guard let price = purchases.price(.plan(y ? .plusYearly : .plusMonthly)) else { return name }
        return name + " " + price
    }

    private var subscriptionTerms: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("Renews automatically at the price shown unless cancelled at least 24 hours before the period ends. Your Apple ID is charged within 24 hours before renewal. To cancel, open Settings on your iPhone, tap your name, then Subscriptions.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if full {
                HStack(spacing: MB.Space.m) {
                    Button("Terms") { openURL(LedgerLinks.terms) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                    Button("Privacy") { openURL(LedgerLinks.privacy) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                }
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

    private var plusMonthlyNote: String {
        let price: String = purchases.price(.plan(.plusMonthly)) ?? ""
        if price.isEmpty { return "" }
        if purchases.trialEligible, let trial = purchases.trialLength(.plusMonthly) { return "\(trial) free, then \(price) a month" }
        return price + " a month"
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
