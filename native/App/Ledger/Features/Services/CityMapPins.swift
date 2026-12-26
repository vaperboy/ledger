import SwiftUI
import UIKit
import Property
import Simulation

struct CityJobPin: Equatable {
    var placeID: String
    var text: String
    var government: Bool
    var icon: MBIcon = .wrench

    static func neighbourPins(_ contests: [CityRivalry], openings: [CityOpeningNear], town: Set<String>, now: Double) -> [CityJobPin] {
        var pins: [CityJobPin] = []
        for c in contests where town.contains(c.mine) {
            if c.status == .asked || c.status == .running {
                pins.append(CityJobPin(placeID: c.mine, text: "Contest", government: false, icon: .star))
            } else if c.hasSticker(now: now) {
                pins.append(CityJobPin(placeID: c.mine, text: "Most guests", government: false, icon: .star))
            }
        }
        for o in openings {
            let waiting: Bool = !o.visited && o.gift == nil
            pins.append(CityJobPin(placeID: o.placeID, text: waiting ? "Opening party" : "New", government: false, icon: waiting ? .gift : .star))
        }
        return pins
    }

    static func centrePins(_ centres: [CityCentreRow]) -> [CityJobPin] {
        centres.filter { $0.free > 0 }.map { (c: CityCentreRow) -> CityJobPin in
            CityJobPin(placeID: c.placeID, text: "\(c.free) \(c.free == 1 ? "unit" : "units") free", government: false, icon: .storefront)
        }
    }

    static func pins(_ jobs: [CityServiceJob]) -> [CityJobPin] {
        jobs.map { (j: CityServiceJob) -> CityJobPin in
            CityJobPin(placeID: j.placeID, text: j.government ? "Town job" : CityServiceReads.jobName(j.kind), government: j.government, icon: icon(j.kind))
        }
    }

    static func icon(_ kind: String?) -> MBIcon {
        switch kind {
        case "burstPipe": return .rain
        case "deadLights": return .sun
        case "brokenLift": return .warning
        case "brokenDoor": return .lock
        case "alarm": return .bell
        default: return .wrench
        }
    }

    static func runDownPins(_ placeIDs: [String]) -> [CityJobPin] {
        placeIDs.sorted().map { (id: String) -> CityJobPin in CityJobPin(placeID: id, text: "Run-down", government: false) }
    }
}

private struct CityJobPinLabel: View {
    var pin: CityJobPin

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBIconView(pin.icon, size: MB.Icon.s, color: MB.brass)
            Text(pin.text).mbText(.pill, color: MB.ink)
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.snug)
        .background(Capsule().fill(MBInk(MB.cardTop)))
        .overlay(Capsule().strokeBorder(MB.hairStrong, lineWidth: MB.Stroke.hair))
    }
}

final class CityJobPinLayer: UIView {
    private var shown: [CityJobPin] = []
    private var serial = -1
    private var views: [(placeID: String, view: UIImageView)] = []

    func show(_ pins: [CityJobPin], scene: CityMapScene) {
        if pins == shown && serial == scene.serial { return }
        shown = pins
        serial = scene.serial
        for held in views { held.view.removeFromSuperview() }
        views = []
        for pin in pins {
            guard let centre = scene.centre(pin.placeID) else { continue }
            let renderer = ImageRenderer(content: CityJobPinLabel(pin: pin))
            renderer.scale = UIScreen.main.scale
            guard let image = renderer.uiImage else { continue }
            let view = UIImageView(image: image)
            view.layer.anchorPoint = CGPoint(x: 0.5, y: 0)
            view.center = centre
            view.isAccessibilityElement = true
            view.accessibilityLabel = pin.text
            view.accessibilityIdentifier = "city-job-pin"
            addSubview(view)
            views.append((placeID: pin.placeID, view: view))
        }
    }

    func settle(zoom: CGFloat, shown visible: Set<String>) {
        let scale = 1 / max(zoom, 0.2)
        for held in views {
            held.view.isHidden = !visible.contains(held.placeID)
            held.view.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
    }
}
