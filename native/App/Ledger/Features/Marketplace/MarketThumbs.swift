import SwiftUI
import GameCore
import Businesses
import PlayerMarket
import Simulation

struct MarketThumb: View {
    var source: ArtSource?
    var icon: MBIcon
    var width: CGFloat = 56
    var height: CGFloat = 44
    var place: PlacePictureKey? = nil

    var body: some View {
        PlaceArtLayer(key: place) {
            ArtImage(source: source, size: CGSize(width: width, height: height), shape: .rounded(0.22)) {
                MBIconWell(icon: icon)
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}

enum MarketPictures {
    static func ownedMachine(_ m: MarketOwnedMachine, _ e: GameEngine) -> ArtSource? { machine(m.ref, e) }

    static func machine(_ ref: AssetRef, _ e: GameEngine) -> ArtSource? {
        let isVehicle: Bool = ref.kind == .vehicle
        guard let record = e.state.holdings.record(ref) else {
            return MarketPhoto.engineEquipment(family: "", isVehicle: isVehicle, seed: String(ref.id))
        }
        let model: [String] = (record.detail["mk"]?.string ?? "").split(separator: ".", maxSplits: 2).map(String.init)
        let line: String = record.detail[isVehicle ? "model" : MachineDetail.line]?.string ?? ""
        let family: String = line.isEmpty ? (model.last ?? "") : line
        let trade: String = record.usedBy.flatMap { e.state.company($0)?.type } ?? (model.count == 3 ? model[1] : "")
        return MarketPhoto.engineEquipment(family: family, trade: isVehicle ? "" : trade, isVehicle: isVehicle, seed: String(ref.id), title: record.detail["name"]?.string ?? "")
    }

    static func building(_ ref: AssetRef, title: String, _ e: GameEngine) -> ArtSource? {
        if ref.kind == .building, let home = e.home(buildingID: ref.id), let photo = HomePictures.photo(design: home.designID) { return photo }
        return TradePicture.premises(title: title, seed: String(ref.id))
    }

    static func property(_ p: MarketSellableProperty) -> ArtSource? {
        TradePicture.premises(title: p.isPlot ? "Plot" : p.title, seed: String(p.id))
    }

    static func business(_ companyID: Int) -> ArtSource? { MarketPhoto.business(seed: String(companyID)) }

    static func deal(_ d: MarketDeal, listings: [PlayerListing]) -> ArtSource? {
        let listing: PlayerListing? = listings.first { (l: PlayerListing) -> Bool in l.id == d.listingID }
        return MarketPhoto.player(kind: d.itemKind, family: listing?.family ?? d.family ?? "", ref: listing?.item["ref"].string ?? "", seed: listing?.itemID ?? d.listingID, title: d.title)
    }

    static func sell(_ target: TradeSellTarget, _ summary: TradeSellSummary, _ e: GameEngine) -> ArtSource? {
        switch target {
        case .good(let id):
            guard let good = summary.goods.first(where: { $0.id == id }) else { return nil }
            if let own: String = GoodPictures.cell(good.good.rawValue) { return ArtLibrary.productSource([own]) }
            return ArtLibrary.productSource(MarketPhoto.goodProducts[good.good.rawValue] ?? ProductArt.keys(tradeID: "", name: good.name, brand: ""))
        case .machine(let ref):
            return summary.machines.first { $0.ref == ref }.flatMap { ownedMachine($0, e) }
        case .property(let ref):
            return summary.properties.first { $0.ref == ref }.flatMap { $0.isPlot ? property($0) : building(ref, title: $0.title, e) }
        case .place(let ref):
            return summary.places.first { $0.ref == ref }.flatMap { building(ref, title: $0.title, e) }
        case .business(let id):
            return business(id)
        }
    }
}
