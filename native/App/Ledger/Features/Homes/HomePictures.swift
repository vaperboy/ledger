import SwiftUI
import Simulation

enum HomePictures {
    #if canImport(UIKit)
    static func art(_ key: String) -> ArtSource? { ArtIndex.url(key).map { .file($0) } }

    static func home(countryCode: String, tier: Int, luxuryItemID: String = "") -> ArtSource? {
        if !luxuryItemID.isEmpty, let own = ArtLibrary.luxurySource(itemID: luxuryItemID) { return own }
        return art(HomeArt.homeKey(countryCode: countryCode, tier: tier)) ?? ArtLibrary.luxurySource(itemID: tier >= 5 ? "h1" : (tier >= 3 ? "h4" : "h3"))
    }

    static func drive(countryCode: String, tier: Int, luxuryItemID: String = "") -> ArtSource? {
        art(HomeArt.driveKey(countryCode: countryCode, tier: tier)) ?? home(countryCode: countryCode, tier: tier, luxuryItemID: luxuryItemID)
    }

    static func car(_ style: CarStyle, angle: CarAngle) -> ArtSource? { art(HomeArt.carKey(style, angle: angle)) }

    static func room(_ room: HomeRoomID, furniture: String) -> ArtSource? { art(HomeArt.roomKey(room, furniture: furniture)) }

    static func thing(_ thing: HomeThing) -> ArtSource? {
        thing.kind == .wine ? art("wine." + thing.artItemID) : ArtLibrary.luxurySource(itemID: thing.artItemID)
    }
    #endif
}

struct HomePhoto: View {
    let source: ArtSource?
    var ratio: CGFloat = 1.5
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    BrandPhoto(source: source, size: geo.size, icon: .building, iconSize: 36)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct HomeDrivePicture: View {
    let countryCode: String
    let tier: Int
    let luxuryItemID: String
    let cars: [HomeCar]

    var body: some View {
        HomePhoto(source: HomePictures.drive(countryCode: countryCode, tier: tier, luxuryItemID: luxuryItemID), ratio: HomeArt.driveRatio)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    if HomePictures.art(HomeArt.driveKey(countryCode: countryCode, tier: tier)) != nil {
                        ForEach(placed, id: \.car.id) { item in
                            parked(item.car, spot: item.spot, in: geo.size)
                        }
                    }
                }
            }
            .accessibilityElement()
            .accessibilityLabel(cars.isEmpty ? "The drive is empty" : "On the drive: " + cars.map(\.title).joined(separator: ", "))
    }

    private var placed: [(car: HomeCar, spot: DriveSpot)] {
        zip(cars, HomeArt.spots(tier: tier)).map { (car: $0.0, spot: $0.1) }.sorted { $0.spot.y < $1.spot.y }
    }

    @ViewBuilder private func parked(_ car: HomeCar, spot: DriveSpot, in size: CGSize) -> some View {
        if let source = HomePictures.car(car.style, angle: spot.angle) {
            let width: CGFloat = size.width * spot.width
            let height: CGFloat = width / HomeArt.carRatio
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(EllipticalGradient(colors: [MB.scrim.opacity(min(1, spot.shadowOpacity * 2)), MB.scrim.opacity(0)]))
                    .frame(width: width * spot.shadowWidth, height: height * spot.shadowHeight)
                ArtImage(source: source, size: CGSize(width: width, height: height), contentMode: .fit, shape: .rounded(0)) { Color.clear }
            }
            .frame(width: width, height: height, alignment: .bottom)
            .position(x: size.width * spot.x, y: size.height * spot.y - height / 2)
        }
    }
}
