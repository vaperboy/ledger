import SwiftUI
import Simulation

struct PaywallView: View {
    let request: PaywallRequest
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @Environment(AdCoordinator.self) private var ads
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var profile = ProfileLocal.shared
    @State private var risen = false
    @State private var sheen: CGFloat = -0.4

    private static let perks: [String] = [
        "No adverts",
        "+\(GoldPrices.proBundleGold.formatted()) gold, once",
        "An exclusive profile icon"
    ]

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                page { actions }
            } else {
                page { EmptyView() }.mbSheetFooter { actions }
            }
        }
        .task { await enter() }
        .onAppear { Analytics.shared.track(.storeView, ["screen": .text("paywall")]) }
        .onChange(of: ent.isPro) { _, now in if now && request.feature != nil { ent.paywall = nil } }
    }

    private func page<A: View>(@ViewBuilder trailing: () -> A) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !request.lead.isEmpty {
                Text(request.lead).mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ProMemberCard(name: memberName, price: purchases.price(.plan(.pro)), perks: Self.perks, sheen: sheen)
                .opacity(risen ? 1 : 0)
                .offset(y: risen || reduceMotion ? 0 : 16)
            if request.title != "Ledger Pro" {
                Text(request.title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            Text("Comfort and looks, never game progress.").mbText(.caption, color: MB.inkSoft)
            trailing()
        }
        .padding(.horizontal, MB.Space.page)
    }

    @ViewBuilder private var actions: some View {
        Button("Open the Store") {
            ent.paywall = nil
            StorePurchase.afterPopup { store.openStore() }
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("paywall-store")
        passLink
        Button("Restore purchases") { Task { await purchases.restore() } }
            .buttonStyle(MBQuietButtonStyle(role: .cancel))
            .frame(maxWidth: .infinity)
    }

    private var memberName: String { profile.shown(store.engine?.state.player.name ?? "") }

    private func enter() async {
        try? await Task.sleep(for: .milliseconds(150))
        withAnimation(MBMotion.resolved(.enter)) { risen = true }
        guard !reduceMotion else { return }
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(MBMotion.timed(.easeInOut, MBMotion.sweep)) { sheen = 1.4 }
    }

    @ViewBuilder private var passLink: some View {
        if ads.canOfferPass {
            Button("Try Pro for a day: watch an ad") {
                Task { if await ads.watchForPass() { ent.paywall = nil } }
            }
            .buttonStyle(MBQuietButtonStyle())
            .frame(maxWidth: .infinity)
            .disabled(ads.isShowing || purchases.isBusy)
            .accessibilityIdentifier("paywall-pass")
        }
    }
}

struct ProMemberCard: View {
    var name: String
    var price: String?
    var perks: [String]
    var sheen: CGFloat = -0.4
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            top
            member
            perkList
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbFeatureCard(sheenPhase: sheen)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Ledger Pro member card, \(name). " + perks.joined(separator: ", "))
    }

    private var top: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MB.Space.s))
        return layout {
            Text("Ledger Pro").mbText(.overline, color: MB.brassHi)
            if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
            priceText
        }
    }

    private var member: some View {
        HStack(spacing: MB.Space.m) {
            PlayerFace(identity: PlayerIdentity(id: name, name: name, isYou: true), size: 56)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(name).mbText(.momentTitle, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.6)
                Text("Member card").mbText(.caption, color: MB.ink)
            }
            Spacer(minLength: MB.Space.s)
            MBIconView(.ledgerMark, size: 28, color: MB.brass)
        }
    }

    private var perkList: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ForEach(perks, id: \.self) { (perk: String) in
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    MBIconView(.check, size: MB.Icon.s, color: MB.gain)
                    Text(perk).mbText(.body, color: MB.inkBright).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private var priceText: some View {
        if let price {
            Text(price).mbText(.bigFigure, color: MB.brassHi)
        } else {
            Text("Price in the Store").mbText(.caption, color: MB.ink)
        }
    }
}

enum LedgerLinks {
    static let terms: URL = URL(string: "https://ledger.vitoma.no/terms.html") ?? URL(fileURLWithPath: "/")
    static let privacy: URL = URL(string: "https://ledger.vitoma.no/privacy.html") ?? URL(fileURLWithPath: "/")
    static let support: URL = URL(string: "https://ledger.vitoma.no/support.html") ?? URL(fileURLWithPath: "/")
}

struct PaywallHost: ViewModifier {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent

    func body(content: Content) -> some View {
        let binding: Binding<PaywallRequest?> = Binding(get: { ent.paywall }, set: { ent.paywall = $0 })
        return content.mbSheet(item: binding, title: { _ in "Ledger Pro" }, detent: .fit) { (request: PaywallRequest) in
            PaywallView(request: request).environment(store)
        }
    }
}

struct PostM7Paywall: ViewModifier {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @State private var armed = false
    @State private var armedAt: Int?
    private static let shownKey = "ledger.paywallAfterM7Shown"

    private var m7Done: Bool {
        guard let e = store.engine else { return false }
        return PlayerGoals.ladder(e.state)?.first(where: { (g: PlayerGoals.LadderGoal) -> Bool in g.id == "M7" })?.done ?? false
    }

    private var shownBefore: Bool { UserDefaults.standard.bool(forKey: Self.shownKey) }

    private var today: Int { store.engine.map { $0.state.week * 7 + $0.state.day } ?? 0 }

    private var ready: Bool {
        armed && today > (armedAt ?? Int.max) && !store.holdsHomeFigures && !store.popupOpen && store.events.stage == nil && ent.paywall == nil
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: m7Done) { old, now in if now && !old && !shownBefore && !ent.isPro { armed = true; armedAt = today } }
            .onChange(of: ready) { _, now in if now { show() } }
    }

    private func show() {
        armed = false
        guard !shownBefore, !ent.isPro else { return }
        UserDefaults.standard.set(true, forKey: Self.shownKey)
        ent.paywall = PaywallRequest(title: "Ledger Pro", lead: "Your first profitable month. Pro removes ads and adds a gold bundle and an exclusive profile icon. The whole game stays free.")
    }
}
