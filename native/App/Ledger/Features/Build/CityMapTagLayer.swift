import UIKit
import Property

final class CityMapTagLayer: UIView {
    private var content = CityMapContent()
    private var dots: [CityMapDot] = []
    private var serial = -1
    private var ask = CityMapAsk()
    private var step: CityMapStep?
    private var placed: [CityMapCallout] = []
    private var shown: [String: (callout: CityMapCallout, view: UIImageView)] = [:]
    private var stamps: [String: CityMapStamp] = [:]
    private let freeDots = CAShapeLayer()
    private let offerDots = CAShapeLayer()
    private(set) var jobs: Set<String> = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        for (dots, hex) in [(freeDots, CityMapTones.freeBuilding), (offerDots, CityMapTones.offer)] {
            dots.fillColor = CityMapTones.colour(hex)
            dots.strokeColor = CityMapTones.colour(CityMapTones.paper)
            layer.addSublayer(dots)
        }
    }

    required init?(coder: NSCoder) { nil }

    func show(_ scene: CityMapScene, ask next: CityMapAsk, jobs pins: [CityJobPin]) {
        let spots: [CityMapJobSpot] = pins.compactMap { (pin: CityJobPin) -> CityMapJobSpot? in
            scene.centre(pin.placeID).map { CityMapJobSpot(placeID: pin.placeID, text: pin.text, at: $0) }
        }
        if serial == scene.serial && ask == next && spots == content.jobs { return }
        content = scene.content
        content.jobs = spots
        dots = scene.dots
        serial = scene.serial
        ask = next
        step = nil
    }

    func settle(zoom: CGFloat, window: CGRect) {
        guard zoom > 0 else { return }
        let next = CityMapStep(zoom: zoom)
        if step != next {
            step = next
            placed = content.callouts(ask, step: next)
            spread(next)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let seen: [CityMapCallout] = content.seen(placed, in: window, zoom: zoom, step: next)
        jobs = Set(seen.filter { $0.kind == .job }.compactMap(\.placeID))
        let wanted: [String: CityMapCallout] = Dictionary(seen.filter { $0.kind != .job }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (id, held) in shown where wanted[id] != held.callout {
            held.view.removeFromSuperview()
            shown[id] = nil
        }
        let scale = CGAffineTransform(scaleX: 1 / zoom, y: 1 / zoom)
        for (id, callout) in wanted {
            if shown[id] == nil, let view = made(callout) { shown[id] = (callout: callout, view: view) }
            shown[id]?.view.transform = scale
        }
        CATransaction.commit()
    }

    func placeID(at point: CGPoint, zoom: CGFloat) -> String? {
        shown.values.first { $0.callout.placeID != nil && $0.callout.kind != .ownDot && $0.callout.frame(scale: zoom).contains(point) }?.callout.placeID
    }

    private func made(_ callout: CityMapCallout) -> UIImageView? {
        let key: String = "\(callout.kind)|\(callout.text)"
        guard let stamp = stamps[key] ?? CityMapStamp.of(callout) else { return nil }
        stamps[key] = stamp
        let view = UIImageView(image: stamp.image)
        view.layer.anchorPoint = CGPoint(x: stamp.foot.x / max(stamp.image.size.width, 1), y: stamp.foot.y / max(stamp.image.size.height, 1))
        view.center = callout.at
        switch callout.kind {
        case .own, .ownDot: view.layer.zPosition = 3
        case .price, .verdict: view.layer.zPosition = 2
        default: view.layer.zPosition = 1
        }
        addSubview(view)
        return view
    }

    private func spread(_ step: CityMapStep) {
        let radius: CGFloat = CGFloat(CityMapCalm.bundled.dot) / step.scale
        let spots: [CityMapDot] = ask.mode == .plain && ask.selection == nil && step.detail != .city ? dots : []
        for (layer, offer) in [(freeDots, false), (offerDots, true)] {
            let path = CGMutablePath()
            for spot in spots where spot.offer == offer {
                path.addEllipse(in: CGRect(x: spot.at.x - radius, y: spot.at.y - radius, width: radius * 2, height: radius * 2))
            }
            layer.lineWidth = 1.4 / step.scale
            layer.path = path
        }
    }
}
