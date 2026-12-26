import SwiftUI
import Simulation

enum HomePictures {
    #if canImport(UIKit)
    static func art(_ key: String) -> ArtSource? { ArtIndex.url(key).map { .file($0) } }

    static func home(countryCode: String, tier: Int, luxuryItemID: String = "") -> ArtSource? {
        if !luxuryItemID.isEmpty, let own = ArtLibrary.luxurySource(itemID: luxuryItemID) { return own }
        return art(HomeArt.homeKey(countryCode: countryCode, tier: tier))
    }

    static func photo(design: String) -> ArtSource? { art("home." + design + ".photo") }

    static func photo(design: String, stage: String?) -> ArtSource? { stage.flatMap { art("home." + design + ".photo." + $0) } }

    static func photo(countryCode: String, tier: Int, luxuryItemID: String = "") -> ArtSource? {
        if !luxuryItemID.isEmpty, let own = ArtLibrary.luxurySource(itemID: luxuryItemID) { return own }
        return art(HomeArt.homeKey(countryCode: countryCode, tier: tier) + ".photo")
    }

    static func car(_ style: CarStyle, angle: CarAngle = .sw) -> ArtSource? { art(HomeArt.carKey(style, angle: angle)) }

    static func room(_ room: HomeRoomID, furniture: String) -> ArtSource? { art(HomeArt.roomKey(room, furniture: furniture)) }

    static func thing(_ thing: HomeThing) -> ArtSource? {
        thing.kind == .wine ? art("wine." + thing.artItemID) : ArtLibrary.luxurySource(itemID: thing.artItemID)
    }
    #endif
}

enum HomeScene: Sendable { case home, room }

struct HomeSketch: Shape {
    let scene: HomeScene

    func path(in r: CGRect) -> Path {
        var p = Path()
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        func line(_ points: [(Double, Double)]) {
            p.move(to: point(points[0].0, points[0].1))
            for next in points.dropFirst() { p.addLine(to: point(next.0, next.1)) }
        }
        switch scene {
        case .home:
            line([(0.1, 0.8), (0.9, 0.8)])
            line([(0.3, 0.8), (0.3, 0.46), (0.5, 0.28), (0.7, 0.46), (0.7, 0.8)])
            line([(0.45, 0.8), (0.45, 0.62), (0.55, 0.62), (0.55, 0.8)])
        case .room:
            line([(0.08, 0.9), (0.28, 0.66), (0.72, 0.66), (0.92, 0.9)])
            line([(0.28, 0.16), (0.28, 0.66)])
            line([(0.72, 0.16), (0.72, 0.66)])
            line([(0.42, 0.28), (0.58, 0.28), (0.58, 0.42), (0.42, 0.42), (0.42, 0.28)])
        }
        return p
    }
}

struct HomePlaceholder: View {
    let scene: HomeScene
    @Environment(\.mbPalette) private var palette

    var body: some View {
        ZStack {
            Rectangle().fill(palette.look.well)
            HomeSketch(scene: scene).stroke(palette.look.inkSoft.opacity(0.4), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

struct HomePhoto: View {
    let source: ArtSource?
    var scene: HomeScene = .home
    var ratio: CGFloat = 1.5
    var fills = false
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    ArtImage(source: source, size: geo.size, contentMode: fills ? .fill : .fit, shape: .rounded(0)) { HomePlaceholder(scene: scene) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: fills ? palette.look.radii.photo : 0, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct HomeCarPicture: View {
    let style: CarStyle
    let onDrive: Bool

    static let pointsPerMetre: Double = 8.5

    var body: some View {
        let angle: CarAngle = onDrive ? .sw : .ne
        let width: Double = (HomeArt.carMetresWide(style, angle: angle) ?? 0) * Self.pointsPerMetre
        let height: Double = width / (HomeArt.aspect(HomeArt.carKey(style, angle: angle)) ?? 1.5)
        ArtImage(source: HomePictures.car(style, angle: angle), size: CGSize(width: width, height: height), contentMode: .fit, shape: .rounded(0)) { Color.clear }
            .frame(width: 92, height: 64)
            .accessibilityHidden(true)
    }
}

struct HomePlotPicture: View {
    let countryCode: String
    let tier: Int
    let cars: [HomeCar]

    var body: some View {
        let key: String = HomeArt.homeKey(countryCode: countryCode, tier: tier)
        let boxes: [HomeCarBox] = HomeArt.place(cars.map(\.style), on: key)
        HomePhoto(source: HomePictures.art(key), ratio: HomeArt.aspect(key) ?? 1.5)
            .overlay(alignment: .topLeading) {
                GeometryReader { (geo: GeometryProxy) in
                    ZStack(alignment: .topLeading) {
                        ForEach(boxes) { (box: HomeCarBox) in
                            car(cars[box.index].style, box: box, in: geo.size)
                        }
                    }
                }
            }
            .accessibilityElement()
            .accessibilityLabel(cars.isEmpty ? "The drive is empty" : "On the drive: " + cars.map(\.title).joined(separator: ", "))
    }

    private func car(_ style: CarStyle, box: HomeCarBox, in size: CGSize) -> some View {
        let frame = CGSize(width: size.width * box.width, height: size.height * box.height)
        return ArtImage(source: HomePictures.car(style), size: frame, contentMode: .fit, shape: .rounded(0)) { Color.clear }
            .offset(x: size.width * box.x, y: size.height * box.y)
    }
}

struct HomeRoomPicture: View {
    let room: HomeRoomID
    let furniture: String
    var styles: [String: String] = [:]
    var art: [String] = []
    var wines: [String] = []

    var body: some View {
        let key: String = HomeArt.roomKey(room, furniture: furniture)
        HomePhoto(source: HomePictures.room(room, furniture: furniture), scene: .room, ratio: HomeArt.aspect(key) ?? 1.2)
            .overlay(alignment: .topLeading) {
                GeometryReader { (geo: GeometryProxy) in
                    ZStack(alignment: .topLeading) {
                        ForEach(HomeArt.layerKeys(room, styles: styles.merging([HomeStyleSlot.furniture.rawValue: furniture]) { $1 }), id: \.self) { (layer: String) in
                            ArtImage(source: HomePictures.art(layer), size: geo.size, contentMode: .fit, shape: .rounded(0)) { Color.clear }
                        }
                        ForEach(Array(zip(art, HomeArt.frames(key)).enumerated()), id: \.offset) { (_, pair: (String, [[Double]])) in
                            painting(pair.0, corners: pair.1, in: geo.size)
                        }
                        if let shelf = HomeArt.shelf(key) {
                            ForEach(Array(zip(wines, shelf.spots).enumerated()), id: \.offset) { (_, pair: (String, [Double])) in
                                bottle(pair.0, spot: pair.1, height: shelf.bottleHeight, in: geo.size)
                            }
                        }
                    }
                }
            }
    }

    @ViewBuilder private func painting(_ itemID: String, corners: [[Double]], in size: CGSize) -> some View {
        let points: [[Double]] = corners.map { [$0[0] * size.width, $0[1] * size.height] }
        let frame = CGSize(width: (length(points[0], points[1]) + length(points[3], points[2])) / 2,
                           height: (length(points[0], points[3]) + length(points[1], points[2])) / 2)
        if let map = QuadMap(width: frame.width, height: frame.height, corners: points), let source = ArtLibrary.luxurySource(itemID: itemID) {
            ArtImage(source: source, size: frame, shape: .rounded(0)) { Color.clear }
                .projectionEffect(projection(map))
        }
    }

    private func length(_ from: [Double], _ to: [Double]) -> Double { hypot(to[0] - from[0], to[1] - from[1]) }

    private func projection(_ map: QuadMap) -> ProjectionTransform {
        var t = ProjectionTransform()
        t.m11 = map.a
        t.m21 = map.b
        t.m31 = map.c
        t.m12 = map.d
        t.m22 = map.e
        t.m32 = map.f
        t.m13 = map.g
        t.m23 = map.h
        t.m33 = 1
        return t
    }

    private func bottle(_ wine: String, spot: [Double], height: Double, in size: CGSize) -> some View {
        let label = HomeArt.data.bottle
        let side: CGFloat = size.height * height / max(0.1, label.bottom - label.top)
        return ArtImage(source: HomePictures.art("wine." + wine), size: CGSize(width: side, height: side), contentMode: .fit, shape: .rounded(0)) { Color.clear }
            .offset(x: size.width * spot[0] - side / 2, y: size.height * spot[1] - side * label.bottom)
    }
}
