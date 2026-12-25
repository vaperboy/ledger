import SwiftUI
import UIKit
import Property
import os

final class CityMapTiles: CATiledLayer {
    private let held = OSAllocatedUnfairLock<CityMapScene?>(initialState: nil)

    override class func fadeDuration() -> CFTimeInterval { 0.12 }

    var scene: CityMapScene? {
        get { held.withLock { $0 } }
        set { held.withLock { $0 = newValue } }
    }

    override func draw(in context: CGContext) {
        guard let scene else { return }
        let zoom: CGFloat = abs(context.ctm.a) / max(contentsScale, 1)
        let token = CityMapDrawTime.begin()
        CityMapPainter(scene: scene, zoom: zoom, clip: context.boundingBoxOfClipPath, density: contentsScale).draw(context)
        CityMapDrawTime.end(token)
    }
}

enum CityMapDrawTime {
    private static let signposter = OSSignposter(subsystem: "ledger", category: "city-map")

    static func begin() -> OSSignpostIntervalState { signposter.beginInterval("tile") }

    static func end(_ state: OSSignpostIntervalState) { signposter.endInterval("tile", state) }
}

struct CityMapAim: Equatable {
    var placeID: String?
    var serial: Int = 0
}

struct CityMapSurface: UIViewRepresentable {
    var scene: CityMapScene
    var selection: String?
    var aim: CityMapAim
    var pins: [CityJobPin] = []
    var vans: [CityVan] = []
    var marks: [String: CityVanMark] = [:]
    var ring: Double? = nil
    var keeps: CityKey? = nil
    var pick: (String?) -> Void

    func makeCoordinator() -> CityMapCoordinator { CityMapCoordinator() }

    func makeUIView(context: Context) -> CityMapScrollView {
        let view = CityMapScrollView()
        view.delegate = context.coordinator
        context.coordinator.view = view
        view.canvas.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(CityMapCoordinator.tapped(_:))))
        return view
    }

    func updateUIView(_ view: CityMapScrollView, context: Context) {
        context.coordinator.pick = pick
        view.ring = ring
        view.keeps = keeps
        view.show(scene, selection: selection, aim: aim)
        view.pin(pins)
        view.drive(vans, marks: marks)
    }
}

@MainActor final class CityMapCoordinator: NSObject, UIScrollViewDelegate {
    weak var view: CityMapScrollView?
    var pick: (String?) -> Void = { _ in }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { view?.canvas }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { view?.settleMarker() }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { if !decelerate { view?.keepViewSoon() } }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { view?.keepViewSoon() }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) { self.view?.keepViewSoon() }

    @objc func tapped(_ gesture: UITapGestureRecognizer) {
        guard let view, let scene = view.scene else { return }
        let at: CGPoint = gesture.location(in: view.canvas)
        if let trip = view.van(at) {
            pick("van:" + trip)
            return
        }
        let near: String? = view.zoomScale >= 0.9 ? scene.walker(at, slack: 12 / view.zoomScale) : nil
        pick(near ?? scene.hit(at, slack: 22 / max(view.zoomScale, 0.1)))
    }
}

final class CityMapScrollView: UIScrollView {
    let canvas = UIView()
    private let tiles = CityMapTiles()
    private let under = CALayer()
    var keeps: CityKey?
    private var keeping: Task<Void, Never>?
    private let marker = CAShapeLayer()
    private let reach = CAShapeLayer()
    var ring: Double?
    private let rim = CAShapeLayer()
    private let jobPins = CityJobPinLayer()
    private let vanLayer = CityVanLayer()
    private(set) var scene: CityMapScene?
    private var selection: String?
    private var aimed = -1
    private var pendingAim: CityMapAim?

    override init(frame: CGRect) {
        super.init(frame: frame)
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        scrollsToTop = false
        maximumZoomScale = 4
        minimumZoomScale = 0.02
        backgroundColor = UIColor(cgColor: CityMapTones.colour(CityMapTones.ground))
        tiles.levelsOfDetail = 8
        tiles.levelsOfDetailBias = 2
        tiles.contentsScale = UIScreen.main.scale
        tiles.tileSize = CGSize(width: 384 * UIScreen.main.scale, height: 384 * UIScreen.main.scale)
        rim.fillColor = nil
        rim.strokeColor = CityMapTones.colour(CityMapTones.ink, alpha: 0.55)
        rim.lineJoin = .round
        marker.fillColor = CityMapTones.colour(CityMapTones.glassLit, alpha: 0.18)
        marker.strokeColor = CityMapTones.colour(CityMapTones.glassLit)
        marker.lineJoin = .round
        reach.fillColor = CityMapTones.colour(CityMapTones.glassLit, alpha: 0.14)
        reach.strokeColor = CityMapTones.colour(CityMapTones.lineYellow)
        under.contentsGravity = .resize
        canvas.layer.addSublayer(under)
        canvas.layer.addSublayer(tiles)
        canvas.layer.addSublayer(reach)
        canvas.layer.addSublayer(rim)
        canvas.layer.addSublayer(marker)
        jobPins.isUserInteractionEnabled = false
        canvas.addSubview(jobPins)
        vanLayer.isUserInteractionEnabled = false
        canvas.addSubview(vanLayer)
        addSubview(canvas)
        canvas.accessibilityIdentifier = "city-map-canvas"
        isAccessibilityElement = false
        accessibilityIdentifier = "city-map"
    }

    required init?(coder: NSCoder) { nil }

    func show(_ next: CityMapScene, selection chosen: String?, aim: CityMapAim) {
        if scene?.serial != next.serial {
            let resized: Bool = scene?.size != next.size
            scene = next
            tiles.scene = next
            if resized {
                let zoom: CGFloat = zoomScale
                zoomScale = 1
                canvas.frame = CGRect(origin: .zero, size: next.size)
                tiles.frame = canvas.bounds
                contentSize = next.size
                zoomScale = zoom
                if aimed < 0 { pendingAim = aim }
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            under.frame = CGRect(origin: .zero, size: next.size)
            if let overview = next.overview { under.contents = overview }
            CATransaction.commit()
            tiles.setNeedsDisplay()
            keepViewSoon()
        }
        selection = chosen
        if aim.serial != aimed { pendingAim = aim }
        settleMarker()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let scene, bounds.width > 0, bounds.height > 0 else { return }
        minimumZoomScale = max(bounds.width / scene.size.width, bounds.height / scene.size.height)
        guard let aim = pendingAim else { return }
        pendingAim = nil
        let first: Bool = aimed < 0
        aimed = aim.serial
        let opening: CGFloat = max(CGFloat(CityMapMetrics.opening) * bounds.width / 390, minimumZoomScale)
        if first { zoomScale = opening }
        let target: CGPoint = aim.placeID.flatMap { scene.centre($0) } ?? scene.heart
        if !first && aim.placeID != nil && zoomScale < 1.6 { zoomScale = 1.8 }
        let offset = CGPoint(x: target.x * zoomScale - bounds.width / 2, y: target.y * zoomScale - bounds.height * 0.42)
        let limit = CGPoint(x: max(0, contentSize.width - bounds.width), y: max(0, contentSize.height - bounds.height))
        setContentOffset(CGPoint(x: min(max(offset.x, 0), limit.x), y: min(max(offset.y, 0), limit.y)), animated: false)
    }

    func keepViewSoon() {
        keeping?.cancel()
        keeping = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled, let self, let key = self.keeps, let scene = self.scene, !scene.bare,
                  self.bounds.width > 0, self.bounds.height > 0, self.zoomScale > 0 else { return }
            let zoom: CGFloat = self.zoomScale
            let rect = CGRect(x: self.contentOffset.x / zoom, y: self.contentOffset.y / zoom, width: self.bounds.width / zoom, height: self.bounds.height / zoom)
            let density: CGFloat = max(self.traitCollection.displayScale, 1)
            Task.detached(priority: .utility) {
                if let image = CityMapOverview.picture(of: scene, rect: rect, zoom: zoom, density: density) { CityMapLastView.save(image, key: key) }
            }
        }
    }

    func pin(_ pins: [CityJobPin]) {
        guard let scene else { return }
        jobPins.show(pins, scene: scene)
        jobPins.settle(zoom: zoomScale)
    }

    func drive(_ vans: [CityVan], marks: [String: CityVanMark]) {
        guard let scene else { return }
        vanLayer.show(vans, marks: marks, scene: scene)
        vanLayer.settle(zoom: zoomScale)
    }

    func van(_ at: CGPoint) -> String? { vanLayer.tripID(at: at, slack: 28 / max(zoomScale, 0.1)) }

    func settleMarker() {
        jobPins.settle(zoom: zoomScale)
        vanLayer.settle(zoom: zoomScale)
        if let ring, let around = scene.flatMap({ made in selection.flatMap { made.ring($0, radius: ring) } }) {
            reach.lineWidth = 2 / max(zoomScale, 0.02)
            reach.lineDashPattern = [NSNumber(value: Double(6 / max(zoomScale, 0.02))), NSNumber(value: Double(4 / max(zoomScale, 0.02)))]
            reach.path = CGPath(ellipseIn: around, transform: nil)
        } else {
            reach.path = nil
        }
        let points: [CGPoint] = scene.flatMap { made in selection.map { made.footprint($0) } } ?? []
        guard !points.isEmpty else {
            marker.path = nil
            rim.path = nil
            return
        }
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        rim.lineWidth = 5 / max(zoomScale, 0.2)
        rim.path = path
        marker.lineWidth = 2.5 / max(zoomScale, 0.2)
        marker.path = path
    }
}
