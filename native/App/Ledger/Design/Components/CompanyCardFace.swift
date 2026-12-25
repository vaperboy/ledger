import SwiftUI
import Property
import Simulation

struct CompanyFace: Equatable {
    var name: String
    var detail: String
    var tradeID: String
    var logoID: String
    var hue: String
    var mark: String
    var backdropID: String
    var rating: String
    var funder: String = ""
}

struct CompanyBackdrop: View {
    var backdropID: String
    var tradeID: String
    var still: Bool = false

    private static let premises: [String: String] = [
        "retail": "shop", "venue": "kitchen", "svc": "office", "prod": "industrial", "logi": "warehouse",
        "rent": "home", "fin": "office", "project": "yard", "energy": "industrial", "club": "gym",
    ]

    private static let places: [String: String] = [
        "airline": "warehouse", "bakery": "kitchen", "barber": "shop", "cardealer": "yard", "carclean": "yard", "carrental": "yard",
        "carrepair": "industrial", "casino": "hotel", "comrent": "office", "dental": "clinic", "farm": "yard", "fuelstation": "yard",
        "fun": "gym", "gym": "gym", "hardware": "warehouse", "hotel": "hotel", "indoorski": "slope", "laundry": "industrial",
        "oilgas": "yard", "parking": "yard", "pcbang": "shop", "pets": "warehouse", "physio": "clinic", "power": "yard",
        "realdev": "office", "salmon": "yard", "skires": "slope", "taxi": "yard", "travel": "shop", "usedcar": "yard",
        "vineyard": "yard", "webshop": "warehouse", "wholesale": "warehouse",
        "pharmacy": "shop", "optician": "shop", "vet": "clinic", "nursery": "clinic", "carehome": "hotel", "florist": "shop", "butcher": "shop", "bookshop": "shop", "jeweller": "shop", "bikeshop": "shop",
        "phonerepair": "shop", "pub": "kitchen", "icecream": "kitchen", "cinema": "gym", "theatre": "gym", "recycling": "yard", "moving": "warehouse", "solar": "industrial", "printer": "shop",
    ]

    static func place(tradeID: String) -> String {
        if let own = places[tradeID] { return own }
        return premises[EmblemCatalog.trades[tradeID]?.2 ?? ""] ?? "office"
    }

    static func fallbackStem(tradeID: String) -> String {
        TradeArt.ownPicture(tradeID: tradeID) ?? "premises." + place(tradeID: tradeID) + "-medium.1"
    }

    var body: some View {
        if let reward = LookKit.item(backdropID) {
            if still {
                ZStack {
                    BackdropFallback(reward: reward)
                    PictureFill(source: CosmeticArt.source(reward), still: true)
                }
            } else {
                BackdropStill(reward: reward, scrim: 0)
            }
        } else {
            PictureFill(source: ArtAsset.source(Self.fallbackStem(tradeID: tradeID)), still: still)
        }
    }
}

struct CompanyCardFace: View {
    var face: CompanyFace
    var width: CGFloat
    var still: Bool = false

    private var height: CGFloat { width / 1.6 }
    private var edge: CGFloat { width * 0.057 }
    private var ink: Color { Color(hex: LookContrast.white) }

    var body: some View {
        let palette: CompanyPalette = CompanyPalette.of(hue: face.hue, tradeID: face.tradeID)
        ZStack(alignment: .topLeading) {
            Color(hex: palette.bottom)
            CompanyBackdrop(backdropID: face.backdropID, tradeID: face.tradeID, still: still)
            tint(palette)
            shade
            LogoTile(logoID: face.logoID, tradeID: face.tradeID, hue: face.hue, mark: face.mark, size: width * 0.25, still: still)
                .padding(edge)
            words
            if let tier = CityFunderBadge.Tier(rawValue: face.funder) {
                FunderMedal(tier: tier, size: width * 0.11)
                    .padding(edge)
                    .frame(width: width, height: height, alignment: .topTrailing)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: width * 0.068, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(face))
    }

    private func tint(_ p: CompanyPalette) -> some View {
        LinearGradient(stops: [.init(color: Color(hex: p.bottom), location: 0.14), .init(color: Color(hex: p.top, opacity: 0.69), location: 0.52),
                               .init(color: Color(hex: p.top, opacity: 0), location: 0.9)], startPoint: .leading, endPoint: .trailing)
    }

    private var shade: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0.38), .init(color: Color(hex: LookContrast.ground, opacity: 0.66), location: 0.62),
                               .init(color: Color(hex: LookContrast.ground, opacity: 0.86), location: 1)], startPoint: .top, endPoint: .bottom)
    }

    static func spoken(_ face: CompanyFace) -> String {
        let rated: String = face.rating.isEmpty ? "" : "Rated \(face.rating) of 5"
        return [face.name, face.detail, rated].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var ratingSize: CGFloat { width * 0.043 }
    private var starGap: CGFloat { ratingSize * 0.3 }

    private var words: some View {
        let ratingWidth: CGFloat = face.rating.isEmpty ? 0 : MBFont.width(face.rating, size: ratingSize, weight: 600) + ratingSize + starGap + edge
        let room: CGFloat = width - edge * 2 - ratingWidth
        return HStack(alignment: .bottom, spacing: edge) {
            VStack(alignment: .leading, spacing: 0) {
                FittedName(name: face.name, width: room, base: width * 0.074, floor: width * 0.052, color: ink, alignment: .leading)
                Text(face.detail).font(MBFont.fixed(size: width * 0.046, weight: 500)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !face.rating.isEmpty {
                HStack(spacing: starGap) {
                    MBIconView(.star, size: ratingSize, color: ink)
                    Text(face.rating).font(MBFont.fixed(size: ratingSize, weight: 600)).foregroundStyle(ink)
                }
                .fixedSize()
            }
        }
        .padding(edge)
        .frame(width: width, height: height, alignment: .bottom)
    }

    @MainActor static func png(_ face: CompanyFace) -> Data {
        let page = CompanyCardFace(face: face, width: 360, still: true)
            .padding(12)
            .background(Color(hex: LookContrast.ground))
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        return renderer.uiImage?.pngData() ?? Data()
    }
}
