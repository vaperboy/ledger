import SwiftUI
import Simulation

@MainActor @Observable
final class StoreShop {
    var pending: PendingAction?
    var shortOfGold = false
    var shortNeed = 0
    var stage: BoxStageRequest?
    var celebration: StoreCelebrationData?
    var tryOn: TryOnRequest?
    var offer: StorePageOffer?
    var info: BoxKind?

    private var session: StoreSession { StoreSession.shared }

    func preview(_ reward: SeasonReward) {
        tryOn = TryOnRequest(reward)
    }

    func needGold(_ need: Int) {
        shortNeed = need
        shortOfGold = true
    }

    func openBox(_ kind: BoxKind) {
        let plan: BoxPlan = BoxPlan(kind: kind, count: 1, stock: session.state.count(kind), gold: session.available)
        BoxTap.run(plan, pending: binding(\.pending), short: { [weak self] (need: Int) in self?.needGold(need) },
                   present: { [weak self] (request: BoxStageRequest) in
                       guard let self else { return }
                       BoxTap.present(request, into: self.binding(\.stage))
                   })
    }

    func openAll(paidAllowed: Bool) {
        let queue = BoxQueue(stock: session.state.boxes, allowed: { (kind: BoxKind) -> Bool in !kind.isPaid || paidAllowed })
        guard !queue.isEmpty else { return }
        BoxTap.present(.all(queue), into: binding(\.stage))
    }

    func ask(_ good: GoldGood) {
        StorePurchase.ask(good, pending: binding(\.pending), priceShown: true, onShort: { [weak self] (price: Int) in self?.needGold(price) }, then: { [weak self] (ok: Bool) in
            guard ok, let self else { return }
            if case .boxBundle(let b) = good {
                StorePurchase.afterPopup { BoxTap.present(.open(b.kind, count: 1), into: self.binding(\.stage)) }
            } else if let data = StoreCelebrationData.make(good) {
                StorePurchase.afterPopup { self.celebration = data }
            }
        })
    }

    func binding<V>(_ path: ReferenceWritableKeyPath<StoreShop, V>) -> Binding<V> {
        Binding(get: { self[keyPath: path] }, set: { self[keyPath: path] = $0 })
    }
}

private struct StoreShopHost: ViewModifier {
    var shop: StoreShop
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content
            .mbConfirm(shop.binding(\.pending))
            .mbSheet(isPresented: shop.binding(\.shortOfGold), title: "Not enough gold", detent: .page) {
                ShortOfGoldCard(needed: shop.shortNeed, onPacks: {
                    shop.shortOfGold = false
                    StorePurchase.afterPopup { store.openStoreGold() }
                })
            }
            .mbSheet(isPresented: infoShown, title: "Chances and rules", detent: .page, bleed: true) {
                LootBoxInfoSheet(kind: shop.info ?? .cabinet, others: StoreChances.kinds.filter { $0 != (shop.info ?? .cabinet) })
            }
            .fullScreenCover(item: shop.binding(\.offer)) { (o: StorePageOffer) in
                StoreOfferPage(offer: o, close: { shop.offer = nil }, buy: { (good: GoldGood) in
                    shop.offer = nil
                    StorePurchase.afterPopup { shop.ask(good) }
                })
                .presentationBackground(MBStoreTone.navy)
            }
            .boxStage(shop.binding(\.stage))
            .cosmeticTryOn(shop.binding(\.tryOn), onShort: { (price: Int) in shop.needGold(price) }, onBox: { (kind: BoxKind) in store.push(.box(kind)) })
            .overlay { celebrationLayer }
            .animation(MBMotion.fade, value: shop.celebration)
    }

    private var infoShown: Binding<Bool> {
        Binding(get: { shop.info != nil }, set: { if !$0 { shop.info = nil } })
    }

    @ViewBuilder private var celebrationLayer: some View {
        if let celebration = shop.celebration {
            StoreCelebration(data: celebration, useNow: {
                shop.celebration = nil
                WardrobeFocus.shared.show(celebration.items.first?.item)
                store.push(.customise)
            }, close: { shop.celebration = nil })
                .transition(.opacity)
        }
    }
}

extension View {
    func storeShop(_ shop: StoreShop) -> some View { modifier(StoreShopHost(shop: shop)) }
}
