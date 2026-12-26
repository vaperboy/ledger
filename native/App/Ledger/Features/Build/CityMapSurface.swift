import SwiftUI
import UIKit
import Property
import os

final class CityMapTiles: CATiledLayer {
    private let held = OSAllocatedUnfairLock<CityMapScene?>(initialState: nil)

    override class func fadeDuration() -> CFTimeInterval { 0.12 }

    private let painted = OSAllocatedUnfairLock<(busy: Int, rects: [CGRect], last: CFTimeInterval)>(initialState: (0, [], 0))
    static let remembered = 400

    var scene: CityMapScene? {
        get { held.withLock { $0 } }
        set { held.withLock { $0 = newValue } }
    }

    func settled(now: CFTimeInterval, visible: CGRect, quiet: CFTimeInterval = 0.3) -> Bool {
        painted.withLock { $0.busy == 0 && now - $0.last >= quiet && CityMapCoverage.covers($0.rects, visible) }
    }

    override func draw(in context: CGContext) {
        guard let scene else { return }
        let zoom: CGFloat = abs(context.ctm.a) / max(contentsScale, 1)
        let clip: CGRect = context.boundingBoxOfClipPath
        painted.withLock { $0.busy += 1 }
        let token = CityMapDrawTime.begin()
        CityMapPainter(scene: scene, zoom: zoom, clip: clip, density: contentsScale).draw(context)
        CityMapDrawTime.end(token)
        painted.withLock {
            $0.busy -= 1
            if $0.rects.count >= Self.remembered { $0.rects.removeFirst() }
            $0.rects.append(clip)
            $0.last = CACurrentMediaTime()
        }
    }
}

enum CityMapCoverage {
    static let steps = 4

    static func covers(_ painted: [CGRect], _ visible: CGRect) -> Bool {
        guard visible.width > 0, visible.height > 0, !painted.isEmpty else { return false }
        for column in 0...steps {
            for row in 0...steps {
                let x: CGFloat = visible.minX + visible.width * (0.02 + 0.96 * CGFloat(column) / CGFloat(steps))
                let y: CGFloat = visible.minY + visible.height * (0.02 + 0.96 * CGFloat(row) / CGFloat(steps))
                if !painted.contains(where: { $0.contains(CGPoint(x: x, y: y)) }) { return false }
            }
        }
        return true
    }
}

enum CityMapDrawTime {
    private static let signposter = OSSignposter(subsystem: "ledger", category: "city-map")

    static func begin() -> OSSignpostIntervalState { signposter.beginInterval("tile") }

    static func end(_ state: OSSignpostIntervalState) { signposter.endInterval("tile", state) }
}

struct CityMapAim: Equatable {
    static let middle: CGFloat = 0.42
    static let abovePanel: CGFloat = 0.3

    var placeID: String?
    var serial: Int = 0
    var fresh = false
    var height: CGFloat = CityMapAim.middle
}

struct CityMapSeen: Equatable, Sendable {
    var close: Bool
    var shown: Int

    static func of(_ spots: [CGPoint], in window: CGRect, zoom: CGFloat) -> CityMapSeen {
        CityMapSeen(close: CityMapDetail.of(zoom: Double(zoom)) == .street, shown: spots.reduce(0) { window.contains($1) ? $0 + 1 : $0 })
    }
}

struct CityMapSurface: UIViewRepresentable {
    var scene: CityMapScene
    var selection: String?
    var aim: CityMapAim
    var pins: [CityJobPin] = []
    var vans: [CityVan] = []
    var marks: [String: CityVanMark] = [:]
    var ring: Double? = nil
    var around: String? = nil
    var keeps: CityKey? = nil
    var mode: CityMapChoice.Mode = .plain
    var band: CGFloat = 0
    var pick: (String?) -> Void
    var ready: (() -> Void)? = nil
    var seen: ((CityMapSeen) -> Void)? = nil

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
        view.around = around
        view.keeps = keeps
        view.ready = ready
        view.seen = seen
        view.band = band
        view.show(scene, selection: selection, aim: aim)
        view.pin(pins, mode: mode)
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
        if let tagged = view.tagged(at) {
            pick(tagged)
            return
        }
        let near: String? = Double(view.zoomScale) >= CityMapCalm.bundled.closeFrom ? scene.walker(at, slack: 12 / view.zoomScale) : nil
        pick(near ?? scene.hit(at, slack: 22 / max(view.zoomScale, 0.1)))
    }
}

final class CityMapScrollView: UIScrollView {
    let canvas = UIView()
    private var tiles = CityMapTiles()
    private var under: CityMapTiles?
    private let sketch = CALayer()
    var keeps: CityKey?
    var ready: (() -> Void)?
    private var watching: Task<Void, Never>?
    private var keeping: Task<Void, Never>?
    private let marker = CAShapeLayer()
    private let reach = CAShapeLayer()
    var ring: Double?
    var around: String?
    private let rim = CAShapeLayer()
    private let standing = CALayer()
    private var stood = ""
    var seen: ((CityMapSeen) -> Void)?
    private var said: CityMapSeen?
    private var counted: (window: CGRect, serial: Int)?
    private let tags = CityMapTagLayer()
    private let jobPins = CityJobPinLayer()
    var band: CGFloat = 0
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
        Self.prepare(tiles)
        canvas.backgroundColor = UIColor(cgColor: CityMapTones.colour(CityMapTones.ground))
        rim.fillColor = nil
        rim.strokeColor = CityMapTones.colour(CityMapTones.ink, alpha: 0.55)
        rim.lineJoin = .round
        marker.fillColor = CityMapTones.colour(CityMapTones.glassLit, alpha: 0.18)
        marker.strokeColor = CityMapTones.colour(CityMapTones.glassLit)
        marker.lineJoin = .round
        reach.fillColor = CityMapTones.colour(CityMapTones.glassLit, alpha: 0.14)
        reach.strokeColor = CityMapTones.colour(CityMapTones.lineYellow)
        sketch.contentsGravity = .resize
        canvas.layer.addSublayer(sketch)
        canvas.layer.addSublayer(tiles)
        canvas.layer.addSublayer(reach)
        canvas.layer.addSublayer(rim)
        canvas.layer.addSublayer(marker)
        canvas.layer.addSublayer(standing)
        tags.isUserInteractionEnabled = false
        canvas.addSubview(tags)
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

    private static func prepare(_ layer: CityMapTiles) {
        layer.levelsOfDetail = 8
        layer.levelsOfDetailBias = 2
        layer.contentsScale = UIScreen.main.scale
        layer.tileSize = CGSize(width: 384 * UIScreen.main.scale, height: 384 * UIScreen.main.scale)
    }

    private func drift(from old: CityMapScene, to next: CityMapScene) -> CGVector {
        let seen = CGPoint(x: (contentOffset.x + bounds.width / 2) / max(zoomScale, 0.02), y: (contentOffset.y + bounds.height / 2) / max(zoomScale, 0.02))
        var best: (far: CGFloat, move: CGVector)?
        for item in old.items {
            guard let was = old.centre(item.id), next.index[item.id] != nil, let now = next.centre(item.id) else { continue }
            let far: CGFloat = hypot(was.x - seen.x, was.y - seen.y)
            if far < (best?.far ?? .greatestFiniteMagnitude) { best = (far, CGVector(dx: now.x - was.x, dy: now.y - was.y)) }
        }
        return best?.move ?? CGVector(dx: next.origin.x - old.origin.x, dy: next.origin.y - old.origin.y)
    }

    private func replace(_ old: CityMapScene, with next: CityMapScene) {
        let resized: Bool = old.size != next.size || old.origin != next.origin
        let move: CGVector = resized ? drift(from: old, to: next) : CGVector(dx: 0, dy: 0)
        if resized {
            let zoom: CGFloat = zoomScale
            let offset: CGPoint = contentOffset
            zoomScale = 1
            canvas.frame = CGRect(origin: .zero, size: next.size)
            contentSize = next.size
            zoomScale = zoom
            contentOffset = CGPoint(x: offset.x + move.dx * zoom, y: offset.y + move.dy * zoom)
        }
        let below: CityMapTiles
        if let kept = under, !tiles.settled(now: CACurrentMediaTime(), visible: visibleCanvas) {
            tiles.removeFromSuperlayer()
            below = kept
        } else {
            under?.removeFromSuperlayer()
            below = tiles
        }
        below.frame = below.frame.offsetBy(dx: move.dx, dy: move.dy)
        under = below
        let above = CityMapTiles()
        Self.prepare(above)
        above.frame = CGRect(origin: .zero, size: next.size)
        above.scene = next
        canvas.layer.insertSublayer(above, above: below)
        tiles = above
        retire(below, after: above)
    }

    var visibleCanvas: CGRect {
        let zoom: CGFloat = max(zoomScale, 0.02)
        let seen = CGRect(x: contentOffset.x / zoom, y: contentOffset.y / zoom, width: bounds.width / zoom, height: bounds.height / zoom)
        return seen.intersection(CGRect(origin: .zero, size: scene?.size ?? .zero))
    }

    private func retire(_ below: CityMapTiles, after above: CityMapTiles) {
        Task { @MainActor [weak self, weak below, weak above] in
            while let self, let below, let above, self.under === below, self.tiles === above {
                if above.settled(now: CACurrentMediaTime(), visible: self.visibleCanvas) {
                    below.removeFromSuperlayer()
                    self.under = nil
                    return
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func watchFirstPaint() {
        watching?.cancel()
        watching = Task { @MainActor [weak self] in
            for _ in 0..<80 {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self else { return }
                if self.tiles.settled(now: CACurrentMediaTime(), visible: self.visibleCanvas) { break }
            }
            guard !Task.isCancelled else { return }
            self?.ready?()
        }
    }

    func show(_ next: CityMapScene, selection chosen: String?, aim: CityMapAim) {
        if scene?.serial != next.serial {
            if let old = scene {
                scene = next
                replace(old, with: next)
            } else {
                scene = next
                tiles.scene = next
                canvas.frame = CGRect(origin: .zero, size: next.size)
                tiles.frame = canvas.bounds
                contentSize = next.size
                pendingAim = aim
                tiles.setNeedsDisplay()
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sketch.frame = CGRect(origin: .zero, size: next.size)
            if let overview = next.overview { sketch.contents = overview }
            CATransaction.commit()
            keepViewSoon()
            if !next.bare { watchFirstPaint() }
        }
        selection = chosen
        if aim.serial != aimed { pendingAim = aim }
        settleMarker()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let scene, bounds.width > 0, bounds.height > 0 else { return }
        minimumZoomScale = CityMapScene.minimumZoom(view: bounds.size, scene: scene.size, built: scene.built)
        if zoomScale < minimumZoomScale && aimed >= 0 { zoomScale = minimumZoomScale }
        defer { settleTags() }
        guard let aim = pendingAim else { return }
        pendingAim = nil
        let first: Bool = aimed < 0
        aimed = aim.serial
        if first || aim.fresh { zoomScale = max(CGFloat(CityMapCalm.bundled.openZoom) * bounds.width / 390, minimumZoomScale) }
        let target: CGPoint = aim.placeID.flatMap { scene.centre($0) } ?? scene.heart
        if aim.placeID != nil && zoomScale < CGFloat(CityMapCalm.bundled.closeFrom) { zoomScale = CGFloat(CityMapCalm.bundled.arrival) }
        let offset = CGPoint(x: target.x * zoomScale - bounds.width / 2, y: target.y * zoomScale - bounds.height * aim.height)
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

    func pin(_ pins: [CityJobPin], mode: CityMapChoice.Mode = .plain) {
        guard let scene else { return }
        jobPins.show(pins, scene: scene)
        tags.show(scene, ask: CityMapAsk(mode: mode, selection: selection), jobs: pins)
        settleTags()
    }

    func tagged(_ at: CGPoint) -> String? { tags.placeID(at: at, zoom: zoomScale) }

    func settleTags() {
        guard scene != nil, bounds.width > 0, zoomScale > 0 else { return }
        let top: CGFloat = min(max(band - (window == nil ? 0 : superview?.convert(frame.origin, to: nil).y ?? 0), 0), bounds.height)
        let seen = CGRect(x: bounds.minX / zoomScale, y: (bounds.minY + top) / zoomScale, width: bounds.width / zoomScale, height: (bounds.height - top) / zoomScale)
        tags.settle(zoom: zoomScale, window: seen)
        jobPins.settle(zoom: zoomScale, shown: tags.jobs)
        report(seen: CGRect(x: bounds.minX / zoomScale, y: bounds.minY / zoomScale, width: bounds.width / zoomScale, height: bounds.height / zoomScale))
    }

    private func report(seen window: CGRect) {
        guard let scene, let seen else { return }
        if let counted, counted.serial == scene.serial, abs(counted.window.minX - window.minX) < window.width / 10,
           abs(counted.window.minY - window.minY) < window.height / 10, abs(counted.window.width - window.width) < window.width / 10 { return }
        counted = (window, scene.serial)
        let now: CityMapSeen = CityMapSeen.of(scene.openSpots, in: window, zoom: zoomScale)
        if now == said { return }
        said = now
        Task { @MainActor in seen(now) }
    }

    func drive(_ vans: [CityVan], marks: [String: CityVanMark]) {
        guard let scene else { return }
        vanLayer.show(vans, marks: marks, scene: scene)
        vanLayer.settle(zoom: zoomScale)
    }

    func van(_ at: CGPoint) -> String? { vanLayer.tripID(at: at, slack: 28 / max(zoomScale, 0.1)) }

    func settleMarker() {
        settleTags()
        vanLayer.settle(zoom: zoomScale)
        let walk: Double = ring ?? Double(CityNeighbourhood.walkMetres()) / Double(CityPlace.cellM2).squareRoot()
        let circles: [CGRect] = scene.map { made in
            [ring == nil ? nil : selection.flatMap { made.ring($0, radius: walk) }, around.flatMap { made.ring($0, radius: walk) }].compactMap { $0 }
        } ?? []
        if !circles.isEmpty {
            reach.lineWidth = 2 / max(zoomScale, 0.02)
            reach.lineDashPattern = [NSNumber(value: Double(6 / max(zoomScale, 0.02))), NSNumber(value: Double(4 / max(zoomScale, 0.02)))]
            let paths = CGMutablePath()
            for circle in circles { paths.addEllipse(in: circle) }
            reach.path = paths
        } else {
            reach.path = nil
        }
        let points: [CGPoint] = scene.flatMap { made in selection.map { made.footprint($0) } } ?? []
        guard !points.isEmpty else {
            marker.path = nil
            rim.path = nil
            stand([], key: "")
            return
        }
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        rim.lineWidth = 5 / max(zoomScale, 0.2)
        rim.path = path
        marker.lineWidth = 2.5 / max(zoomScale, 0.2)
        marker.path = path
        let sharp = Int((log2(max(zoomScale, 0.02)) * 2).rounded(.up))
        let shown: Bool = zoomScale >= CityMapScene.picturedFrom
        let key: String = shown ? "\(scene?.serial ?? 0).\(selection ?? "").\(sharp)" : ""
        if key != stood { stand(shown ? scene.flatMap { made in selection.map { made.standing(on: $0) } } ?? [] : [], key: key) }
    }

    private func stand(_ pictures: [CityMapStanding], key: String) {
        if stood == key && pictures.isEmpty { return }
        stood = key
        let density: CGFloat = max(traitCollection.displayScale, 1) * max(zoomScale, 0.1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        standing.sublayers = pictures.compactMap { (one: CityMapStanding) -> CALayer? in
            guard let image = SpriteShelf.shared.image(one.art, pixels: Int((max(one.frame.width, one.frame.height) * density).rounded(.up))) else { return nil }
            let layer = CALayer()
            layer.frame = one.frame
            layer.contents = image
            layer.contentsGravity = .resize
            return layer
        }
        CATransaction.commit()
    }
}
