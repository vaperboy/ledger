import SwiftUI
import Countries
import Businesses
import Simulation

private struct StoreBrandCar: Identifiable {
    var brand: String
    var car: String
    var price: Double
    var photo: ArtSource?
    var id: String { brand }

    static func all(_ engine: GameEngine) -> [StoreBrandCar] {
        let cars: [Luxury.Item] = Luxury.categories.flatMap { $0.items }.filter { !$0.brand.isEmpty }
        let grouped: [String: [Luxury.Item]] = Dictionary(grouping: cars, by: \.brand)
        return grouped.compactMap { (brand: String, items: [Luxury.Item]) -> StoreBrandCar? in
            guard let cheapest = items.map({ (i: Luxury.Item) -> (Luxury.Item, Double) in (i, engine.luxuryPrice(itemID: i.id)) })
                .min(by: { $0.1 < $1.1 }) else { return nil }
            return StoreBrandCar(brand: brand, car: cheapest.0.name, price: cheapest.1, photo: ArtLibrary.luxurySource(itemID: cheapest.0.id))
        }
        .sorted { $0.price == $1.price ? $0.brand < $1.brand : $0.price < $1.price }
    }
}

struct StoreBeyondShelf: View {
    @Environment(GameStore.self) private var store
    @ObservedObject private var local = ProfileLocal.shared
    @State private var cars: [StoreBrandCar] = []

    private static let carWidth: CGFloat = 200

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let engine = store.engine, !cars.isEmpty {
                showroom(engine.homeCurrency)
            }
            StoreShelfTitle(title: "Keep looking")
            door(title: "Homes and garages", line: "Buy a place to live and park your cars.", identifier: "store-beyond-homes", action: { store.openMarketHomes() }) {
                StoreItemPicture(name: "garage.designer", symbol: "house.fill", size: 150)
            }
            door(title: "Looks from other players", line: "Fixed prices and auctions.", identifier: "store-beyond-players", action: { store.openApp(.marketplace, tab: .buy) }) {
                HStack(spacing: -MB.Space.l) {
                    BankCardFace(cardID: StorePlayer.cardID, balance: "", digits: "", width: 130)
                        .rotationEffect(.degrees(-10))
                    BoxPicture(kind: .elite, size: 90)
                }
            }
            door(title: "Your wardrobe", line: "Put on what you own.", identifier: "store-beyond-wardrobe", action: { store.push(.customise) }) {
                HalfBodyAvatar(look: local.avatar, width: 120)
                    .frame(height: 118, alignment: .top)
                    .clipped()
            }
        }
        .task { if let engine = store.engine { cars = StoreBrandCar.all(engine) } }
    }

    private func showroom(_ currency: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreShelfTitle(title: "Luxury showroom", line: "Cars are bought with game money, not gold.")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: MBStoreTone.gap) {
                    ForEach(cars) { (c: StoreBrandCar) in carTile(c, currency) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private func carTile(_ c: StoreBrandCar, _ currency: Currency) -> some View {
        let price: String = "From " + currency.compact(c.price)
        return Button { MBHaptics.play(.tick); store.openApp(.luxury) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(width: Self.carWidth, height: 126)
                    .overlay {
                        ArtLoaded(source: c.photo, size: CGSize(width: Self.carWidth, height: 126)) { phase in
                            if let picture = phase.image {
                                picture.resizable().scaledToFill()
                            } else {
                                ArtPlaceholder(shape: .rounded(0))
                            }
                        }
                    }
                    .clipped()
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(c.brand).storeText(.button)
                    Text(c.car).storeText(.note, MBStoreTone.soft).lineLimit(1).minimumScaleFactor(0.7)
                    Text(price).storeText(.name, MBStoreTone.gold)
                }
                .padding(MB.Space.s)
                .frame(width: Self.carWidth, alignment: .leading)
            }
            .storeTile(edge: MBStoreTone.collectionRay.opacity(0.4))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([c.brand, c.car, price].joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-brand-" + c.brand)
    }

    private func door<Picture: View>(title: String, line: String, identifier: String, action: @escaping () -> Void, @ViewBuilder picture: () -> Picture) -> some View {
        let art: Picture = picture()
        return Button { MBHaptics.play(.tick); action() } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).storeText(.button)
                    Text(line).storeText(.note, MBStoreTone.soft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                art.frame(width: 150, height: 118).clipped().accessibilityHidden(true)
            }
            .padding(MB.Space.m)
            .storeTile(edge: MBStoreTone.ink.opacity(0.18))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + ", " + line)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }
}
