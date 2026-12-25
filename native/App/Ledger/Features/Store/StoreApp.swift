import SwiftUI
import Simulation

@MainActor @Observable
final class StoreFocus {
    static let shared = StoreFocus()
    var target: String?
}

extension View {
    func storeGround() -> some View {
        environment(\.mbPlaceGround, .picture(.file("ground.store")))
            .environment(\.mbScreenBackground, MBSkinCatalog.defaultBackground)
    }
}

struct StoreApp: View {
    @Environment(OnlineSession.self) private var online
    @Environment(PurchaseManager.self) private var purchases
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    @Environment(\.mbTabActive) private var tabActive
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    private let focus = StoreFocus.shared
    @State private var tier: BoxKind = .eventElite
    @State private var shop = StoreShop()

    var body: some View {
        ScrollView {
            VStack(spacing: MB.Space.m) {
                front
                doors
                StoreRowLink(title: "More", note: "Chances, restore, help", identifier: "store-more") { push(.more) }
                    .padding(.horizontal, MB.Space.page)
            }
            .padding(.bottom, MB.Space.m)
            .frame(maxWidth: 560)
            .containerRelativeFrame(.horizontal)
        }
        .scrollIndicators(.hidden)
        .background(MBStoreTone.navy.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .mbClearsTabBar { MBStoreTone.navy.ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .task { StorePlayer.gameName = store.engine?.state.player.name ?? ""; await session.load(); if !purchases.catalogLoaded { await purchases.loadProducts() } }
        .onChange(of: tabActive, initial: true) { _, now in if now { Analytics.shared.track(.storeView, ["screen": .text("store")]); takeFocus() } }
        .onChange(of: focus.target) { _, _ in takeFocus() }
        .storeShop(shop)
        .storeGround()
    }

    private var header: some View {
        HStack(spacing: MB.Space.s) {
            Text("Store").storeText(.section).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            MBGoldPill(id: "store", open: { store.openStoreGold() })
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.snug)
        .background(MBStoreTone.navy.ignoresSafeArea(edges: .top))
    }

    private var front: some View {
        StoreHero(boxes: session.eventBoxes, paidAllowed: paidBoxesAllowed, selected: tier,
                  select: { (kind: BoxKind) in tier = kind }, open: shop.openBox, see: see,
                  openAll: { shop.openAll(paidAllowed: paidBoxesAllowed) },
                  stock: stock, rewards: rewards,
                  collect: { store.openGoals(tab: .pass) })
    }

    private var doors: some View {
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MBStoreTone.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 2)
        let deals: Int = session.deals.count
        let kinds: Int = StoreChances.kinds.filter { $0.isPaid }.count
        return LazyVGrid(columns: columns, spacing: MBStoreTone.gap) {
            door(title: "Looks", note: deals > 0 ? "\(deals) on sale" : "Backdrops and cards", identifier: "store-door-looks", action: { push(.looks) }) {
                doorBackdrop
            }
            door(title: "Boxes", note: "\(kinds) kinds", identifier: "store-door-boxes", action: { push(.boxes) }) {
                BoxPicture(kind: .elite, size: 60)
            }
            door(title: "Gold", note: "Free or buy", identifier: "store-door-gold", action: { store.openStoreGold() }) {
                if let pack = StorePurchase.bestPack { GoldPackPicture(pack: pack, size: 60) }
            }
            door(title: "Plans and pass", note: rewards == 0 ? "Season Pass" : rewards == 1 ? "1 reward ready" : "\(rewards) rewards ready", identifier: "store-door-plans", action: { push(.plans) }) {
                StoreItemPicture(name: "offer.battlepass", symbol: "ticket.fill", size: 60)
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private func door<Picture: View>(title: String, note: String, identifier: String, action: @escaping () -> Void, @ViewBuilder picture: () -> Picture) -> some View {
        let art: Picture = picture()
        return Button { MBHaptics.play(.tick); action() } label: {
            HStack(spacing: MB.Space.xs) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).storeText(.name)
                    Text(note).storeText(.note, MBStoreTone.gold)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                art.frame(width: 60, height: 66).accessibilityHidden(true)
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile(radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + ", " + note)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private var doorBackdrop: some View {
        if let item = StoreLooks.backgrounds.first, let reward = SeasonRewards.item(item.id) {
            StorePrizeArt(reward: reward, width: 60, height: 66)
                .frame(width: 60, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: MBStoreTone.tileRadius, style: .continuous))
        }
    }

    private var stock: [BoxKind] {
        let allowed: Bool = paidBoxesAllowed
        return BoxKind.allCases.filter { session.state.count($0) > 0 && (!$0.isPaid || allowed) }
    }

    private var rewards: Int {
        let pass: SeasonPass = season.pass
        guard pass.daysLeft(today: season.today) > 0 else { return 0 }
        return pass.claimableCount(isPlus: season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder))
    }

    private func push(_ page: StorePage) {
        store.push(.storePage(page))
    }

    private func see(_ kind: BoxKind) {
        store.push(.box(kind))
    }

    private func takeFocus() {
        guard tabActive, let target = focus.target, let row = StoreRow(target: target) else { return }
        focus.target = nil
        switch row {
        case .pass, .plans: push(.plans)
        case .boxes: push(.boxes)
        case .gold: store.openStoreGold()
        case .deals: push(.offers)
        default: break
        }
    }

    private var paidBoxesAllowed: Bool {
        if case .open(let paid) = StoreGate.access(countryCode: online.profile?.countryCode) { return paid }
        return false
    }
}
