import SwiftUI
import UIKit
import Property
import Simulation

struct CityVanTrips: ScreenSummary {
    var trips: [CityTrip]

    var owned: [Int: Int] { Dictionary(trips.map { ($0.companyID, 1) }, uniquingKeysWith: +) }

    func vans(minute: Int) -> [CityVan] { CityStreetLife.vans(trips, owned: owned, minute: minute) }
}

extension CityMapScene {
    func drive(from: String, to: String) -> [CGPoint] {
        guard let a = index[from].map({ items[$0] }), let b = index[to].map({ items[$0] }) else { return [] }
        let start = (x: a.x + a.side / 2, y: a.y + a.side / 2)
        let end = (x: b.x + b.side / 2, y: b.y + b.side / 2)
        return [point(start.x, start.y), point(end.x, start.y), point(end.x, end.y)]
    }
}

private struct CityVanBadge: View {
    var body: some View {
        MBIconView(.truck, size: MB.Icon.m, color: CityMapGlass.dark)
            .frame(width: MB.Space.touch, height: MB.Space.touch)
            .background(Circle().fill(CityMapGlass.card))
            .overlay(Circle().strokeBorder(CityMapGlass.lit, lineWidth: 3))
    }
}

private struct CityVanEnd: View {
    var icon: MBIcon

    var body: some View {
        MBIconView(icon, size: MB.Icon.m, color: CityMapGlass.dark)
            .frame(width: 34, height: 34)
            .background(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(CityMapGlass.card))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).strokeBorder(CityMapGlass.lit, lineWidth: 2))
    }
}

final class CityVanLayer: UIView {
    private var shown: [CityVan] = []
    private var serial = -1
    private var routes: [CAShapeLayer] = []
    private var badges: [(tripID: String, view: UIImageView)] = []
    private var ends: [UIImageView] = []

    func show(_ vans: [CityVan], scene: CityMapScene) {
        if vans.map(\.trip.id) == shown.map(\.trip.id) && serial == scene.serial { return }
        shown = vans
        serial = scene.serial
        for route in routes { route.removeFromSuperlayer() }
        for held in badges { held.view.removeFromSuperview() }
        for end in ends { end.removeFromSuperview() }
        ends = []
        routes = []
        badges = []
        let renderer = ImageRenderer(content: CityVanBadge())
        renderer.scale = UIScreen.main.scale
        guard let image = renderer.uiImage else { return }
        let from = ImageRenderer(content: CityVanEnd(icon: .factory))
        let to = ImageRenderer(content: CityVanEnd(icon: .store))
        from.scale = UIScreen.main.scale
        to.scale = UIScreen.main.scale
        var marked: Set<String> = []
        for van in vans {
            for (placeID, picture) in [(van.trip.fromPlaceID, from.uiImage), (van.trip.toPlaceID, to.uiImage)] where marked.insert(placeID).inserted {
                guard let centre = scene.centre(placeID), let picture else { continue }
                let end = UIImageView(image: picture)
                end.center = centre
                addSubview(end)
                ends.append(end)
            }
            let points: [CGPoint] = scene.drive(from: van.trip.fromPlaceID, to: van.trip.toPlaceID)
            guard points.count > 1 else { continue }
            let route = CAShapeLayer()
            let line = CGMutablePath()
            line.addLines(between: points)
            route.path = line
            route.fillColor = nil
            route.strokeColor = CityMapTones.colour(CityMapTones.glassLit)
            route.lineJoin = .round
            route.lineCap = .round
            layer.addSublayer(route)
            routes.append(route)
            let done: CGFloat = CGFloat(min(max(van.progressPercent, 0), 100)) / 100
            let ahead: [CGPoint] = CityVanLayer.rest(points, after: done)
            let view = UIImageView(image: image)
            view.center = ahead[ahead.count - 1]
            view.isAccessibilityElement = true
            view.accessibilityLabel = "Delivery van"
            view.accessibilityIdentifier = "city-van"
            addSubview(view)
            let drive = CAKeyframeAnimation(keyPath: "position")
            drive.values = ahead.map { NSValue(cgPoint: $0) }
            drive.calculationMode = .paced
            drive.duration = max(1, Double(van.trip.minutes) * Double(1 - done) * 60)
            view.layer.add(drive, forKey: "drive")
            badges.append((tripID: van.trip.id, view: view))
        }
    }

    static func rest(_ points: [CGPoint], after share: CGFloat) -> [CGPoint] {
        let lengths: [CGFloat] = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        var left: CGFloat = lengths.reduce(0, +) * share
        for (number, length) in lengths.enumerated() {
            if left <= length && length > 0 {
                let part: CGFloat = left / length
                let here = CGPoint(x: points[number].x + (points[number + 1].x - points[number].x) * part,
                                   y: points[number].y + (points[number + 1].y - points[number].y) * part)
                return [here] + Array(points.dropFirst(number + 1))
            }
            left -= length
        }
        return [points[points.count - 1]]
    }

    func settle(zoom: CGFloat) {
        let scale: CGFloat = 1 / max(zoom, 0.2)
        for held in badges { held.view.transform = CGAffineTransform(scaleX: scale, y: scale) }
        for end in ends { end.transform = CGAffineTransform(scaleX: scale, y: scale) }
        for route in routes {
            route.lineWidth = 4 * scale
            route.lineDashPattern = [NSNumber(value: Double(10 * scale)), NSNumber(value: Double(8 * scale))]
        }
    }

    func tripID(at point: CGPoint, slack: CGFloat) -> String? {
        badges.first { held in
            let at: CGPoint = held.view.layer.presentation()?.position ?? held.view.center
            return hypot(at.x - point.x, at.y - point.y) <= slack
        }?.tripID
    }
}
