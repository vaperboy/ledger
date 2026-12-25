import SwiftUI
import Simulation

struct PurchasePageShell<Picture: View, Detail: View>: View {
    var close: () -> Void
    @ViewBuilder var picture: () -> Picture
    @ViewBuilder var detail: () -> Detail

    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.openURL) private var openURL
    @State private var result: PurchaseSummary?

    var body: some View {
        ZStack(alignment: .top) {
            ground
            VStack(spacing: 0) {
                topBar
                if let result { done(result) } else { offer }
            }
        }
        .environment(\.mbPalette, .game)
        .animation(MBMotion.enter, value: result?.id)
        .accessibilityIdentifier("purchase-page")
        .onAppear { purchases.pageAppeared() }
        .onDisappear {
            purchases.pageGone()
            purchases.notice = nil
            if result != nil { purchases.linkDue = true }
        }
        .onChange(of: purchases.receiptShown?.id) { _, _ in take() }
    }

    private var ground: some View {
        StoreLookGround(strength: result == nil ? 0.25 : 0.55)
    }

    private var topBar: some View {
        HStack {
            MBRoundButton(icon: .back, label: "Back", size: 44) { MBHaptics.play(.close); close() }
                .accessibilityIdentifier("popup-close")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
    }

    private var offer: some View {
        ScrollView {
            VStack(spacing: MB.Space.l) {
                picture()
                if let notice = purchases.notice { told(notice) }
                detail()
                foot
            }
            .padding(.horizontal, MBStoreTone.side)
            .padding(.vertical, MB.Space.m)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }

    private func told(_ notice: PurchaseNotice) -> some View {
        VStack(spacing: MB.Space.s) {
            Text(notice.title).storeText(.name, notice.kind == .failure ? MBStoreTone.urgent : MBStoreTone.gold)
            ForEach(Array(notice.lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                Text(line).storeText(.note, MBStoreTone.soft)
            }
            if let item = notice.retry {
                Button("Retry payment") { purchases.notice = nil; purchases.confirm(item) }
                    .buttonStyle(MBStoreQuietButtonStyle())
                    .accessibilityIdentifier("purchase-notice-retry")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(MB.Space.m)
        .storeTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("purchase-notice")
    }

    private var foot: some View {
        VStack(spacing: MB.Space.s) {
            Button("Restore purchases") { Task { await purchases.restore() } }
                .buttonStyle(MBStoreQuietButtonStyle())
                .disabled(purchases.isBusy)
                .accessibilityIdentifier("purchase-restore")
            HStack(spacing: MB.Space.l) {
                Button("Terms") { openURL(LedgerLinks.terms) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
                Button("Privacy") { openURL(LedgerLinks.privacy) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        }
    }

    private func done(_ r: PurchaseSummary) -> some View {
        VStack(spacing: MB.Space.l) {
            picture()
            MBSeal(text: "Yours").mbSealLand(true)
            Text(r.title).storeText(.title).multilineTextAlignment(.center)
            VStack(spacing: MB.Space.s) {
                ForEach(Array(r.rows.enumerated()), id: \.offset) { (_: Int, row: PurchaseSummary.Row) in
                    PurchaseLine(name: row.name, value: row.value)
                }
                PurchaseLine(name: "Paid", value: r.total)
            }
            .padding(MB.Space.m)
            .storeTile()
            Spacer(minLength: 0)
            Button("Done") { MBHaptics.play(.tick); close() }
                .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                .accessibilityIdentifier("purchase-page-done")
        }
        .padding(.horizontal, MBStoreTone.side)
        .padding(.vertical, MB.Space.m)
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private func take() {
        guard let r = purchases.receiptShown else { return }
        purchases.receiptShown = nil
        purchases.notice = nil
        result = r
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
    }
}

struct PurchaseLine: View {
    var name: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(name).storeText(.body, MBStoreTone.soft)
            Spacer(minLength: MB.Space.s)
            Text(value).storeText(.name).multilineTextAlignment(.trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

struct PurchasePagePicture: View {
    var art: String

    var body: some View {
        Color.clear
            .frame(height: 240)
            .overlay { MBArt(.file(art), contentMode: .fill) }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct PurchasePage: View {
    var request: PurchasePageRequest
    var close: () -> Void

    var body: some View {
        switch request {
        case .plan(let plan): PlanPage(plan: plan, close: close)
        case .item(let item): ItemPage(item: item, close: close)
        }
    }
}

private struct PlanPage: View {
    var plan: StorePlan
    var close: () -> Void
    @Environment(Entitlements.self) private var ent

    private var full: Bool { plan == .plus && !ent.isPlus && !ent.ownsPro }

    var body: some View {
        PurchasePageShell(close: close) {
            PurchasePagePicture(art: plan.art)
        } detail: {
            Text(plan.title).storeText(full ? .section : .title).accessibilityAddTraits(.isHeader)
            if let flair = plan.worn {
                StoreNameTag(flair: flair)
            }
            if !full {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    ForEach(PlanOptions.perks(plan), id: \.self) { (perk: String) in PurchaseGain(text: perk) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.m)
                .storeTile()
            }
            if plan == .plus, let club = SupporterClub.current() { ClubFlairs(piece: club) }
            PlanOptions(plan: plan, full: full)
            if AccountGate.shared.isGuest() {
                Text("No account needed. The plan stays with your Apple ID. Gold and pass rewards are added when you make an account.")
                    .storeText(.note, MBStoreTone.soft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("plan-guest-note")
            }
        }
    }
}

struct PurchaseGain: View {
    var text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            MBIconView(.check, size: MB.Icon.s, color: MBStoreTone.gold)
            Text(text).storeText(.body).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PurchaseOffer: Equatable {
    var title: String
    var gains: [String]
    var terms: String
    var art: String?

    @MainActor static func of(_ item: PurchaseItem, firstPurchase: Bool) -> PurchaseOffer {
        switch item {
        case .goldPack(let id):
            guard let pack = GoldStore.packs.first(where: { (p: GoldPack) -> Bool in p.id == id }) else { break }
            let gold: String = StoreText.gold(GoldStore.totalGold(pack, firstPurchase: firstPurchase))
            var gains: [String] = [gold + " for your wallet"]
            if firstPurchase { gains.append("Double gold, because this is your first of this size") }
            return PurchaseOffer(title: gold, gains: gains, terms: StoreText.goldRule, art: nil)
        case .starterPack:
            var gains: [String] = [StoreText.gold(GoldPrices.starterPackGold) + " for your wallet"]
            if let look = GoldCosmetics.cosmetic(PlanPerks.starterLook) { gains.append("A look made for this pack: " + look.item.title) }
            return PurchaseOffer(title: "Starter Pack", gains: gains, terms: "Once per player. " + StoreText.goldRule, art: nil)
        case .seasonBundle:
            return season(GoldStore.seasonBundle, art: "offer.battlepass")
        case .seasonLevels:
            return season(GoldStore.seasonLevels, art: "offer.seasonlevels")
        case .plan, .perk:
            break
        }
        return PurchaseOffer(title: "Store", gains: [], terms: "", art: nil)
    }

    @MainActor private static func season(_ bundle: SeasonBundle, art: String) -> PurchaseOffer {
        var gains: [String] = ["The premium rewards of this season", StorePurchase.boxText(bundle)]
        let climbed: Int = SeasonCatalog.active(SeasonModel.shared.pass.seasonNumber)?.rewards
            .filter { (r: SeasonReward) -> Bool in r.premium && r.kind == .gold }
            .reduce(0) { (sum: Int, r: SeasonReward) -> Int in sum + r.amount } ?? 0
        if climbed > 0 { gains.append(StoreText.gold(climbed) + " on the premium steps as you reach them") }
        if bundle.gold > 0 { gains.append(StoreText.gold(bundle.gold)) }
        if bundle.tiers > 0 { gains.append("\(bundle.tiers) steps unlocked at once") }
        return PurchaseOffer(title: bundle.name, gains: gains, terms: StorePassShelf.termsLine(bundle), art: art)
    }
}

private struct ItemPage: View {
    var item: PurchaseItem
    var close: () -> Void
    @Environment(PurchaseManager.self) private var purchases

    private var offer: PurchaseOffer { PurchaseOffer.of(item, firstPurchase: pack.map { (p: GoldPack) -> Bool in StoreSession.shared.state.isFirst(p) } ?? false) }

    private var pack: GoldPack? {
        guard case .goldPack(let id) = item else { return nil }
        return GoldStore.packs.first { (p: GoldPack) -> Bool in p.id == id }
    }

    var body: some View {
        PurchasePageShell(close: close) {
            if let art = offer.art {
                PurchasePagePicture(art: art)
            } else if let pack {
                GoldPackPicture(pack: pack, size: 200).frame(height: 240).frame(maxWidth: .infinity)
            } else if item == .starterPack, let smallest = GoldStore.packs.first {
                GoldPackPicture(pack: smallest, size: 200).frame(height: 240).frame(maxWidth: .infinity)
            }
        } detail: {
            Text(offer.title).storeText(.title).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                ForEach(offer.gains, id: \.self) { (gain: String) in PurchaseGain(text: gain) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.m)
            .storeTile()
            StoreAppStoreButton(item: item, title: purchases.price(item).map { (x: String) -> String in "Buy \u{00B7} " + x } ?? "Buy", identifier: "purchase-page-buy", style: .regular, buysNow: true)
            Text(offer.terms).storeText(.note, MBStoreTone.faint).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PurchasePages: ViewModifier {
    var inCover: Bool
    @Environment(PurchaseManager.self) private var purchases

    func body(content: Content) -> some View {
        let manager: PurchaseManager = purchases
        let page = Binding<PurchasePageRequest?>(
            get: { PurchasePageRule.rootShows(covers: manager.covers) != inCover ? manager.page : nil },
            set: { manager.page = $0 })
        return content.fullScreenCover(item: page) { (r: PurchasePageRequest) in
            PurchasePage(request: r, close: { manager.page = nil })
                .presentationBackground(MBStoreTone.navy)
        }
    }
}

struct PurchaseCoverCount: ViewModifier {
    var up: Bool
    @Environment(PurchaseManager.self) private var purchases

    func body(content: Content) -> some View {
        content.onChange(of: up) { _, now in purchases.covers = max(0, purchases.covers + (now ? 1 : -1)) }
    }
}

extension View {
    func purchasePages(inCover: Bool = false) -> some View { modifier(PurchasePages(inCover: inCover)) }
}
