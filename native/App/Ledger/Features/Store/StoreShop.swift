import SwiftUI
import Simulation

@MainActor @Observable
final class StoreShop {
    var pending: PendingAction?
    var shortOfGold = false
    var shortNeed = 0
    var shortKind: BoxKind?
    var stage: BoxStageRequest?
    var celebration: StoreCelebrationData?
    var offer: StorePageOffer?

    private var session: StoreSession { StoreSession.shared }

    func needGold(_ need: Int, for kind: BoxKind? = nil) {
        shortNeed = need
        shortKind = kind
        shortOfGold = true
    }

    func openBox(_ kind: BoxKind) {
        let plan: BoxPlan = BoxPlan(kind: kind, count: 1, stock: session.state.count(kind), gold: session.available)
        BoxTap.run(plan, pending: binding(\.pending), short: { [weak self] (need: Int) in self?.needGold(need, for: kind) },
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
                ShortOfGoldCard(needed: shop.shortNeed, art: shop.shortKind.map { BoxPicture.name($0) }, what: shop.shortKind?.title ?? "", onFree: {
                    shop.shortOfGold = false
                    StorePurchase.afterPopup { store.push(.storePage(.freeGold)) }
                }, onPacks: {
                    shop.shortOfGold = false
                    StorePurchase.afterPopup { store.openStoreGold() }
                })
            }
            .fullScreenCover(item: shop.binding(\.offer)) { (o: StorePageOffer) in
                StoreOfferPage(offer: o, close: { shop.offer = nil }, buy: { (good: GoldGood) in
                    shop.offer = nil
                    StorePurchase.afterPopup { shop.ask(good) }
                })
                .presentationBackground(MBStoreTone.navy)
            }
            .boxStage(shop.binding(\.stage))
            .overlay { celebrationLayer }
            .animation(MBMotion.fade, value: shop.celebration)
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
