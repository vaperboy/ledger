import SwiftUI
import UIKit
import Property
import Simulation

enum CityMapInk {
    static func tone(_ hex: UInt32, alpha: Double = 1) -> UIColor { UIColor(cgColor: CityMapTones.colour(hex, alpha: alpha)) }

    static func string(_ text: String, size: CGFloat, _ hex: UInt32) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: CityMapType.font(size: size, weight: 800), .foregroundColor: tone(hex)])
    }

    static func word(_ text: String, at: CGPoint, size: CGFloat, _ context: CGContext) {
        let string: NSAttributedString = string(text, size: size, CityMapTones.ink)
        let extent: CGSize = string.size()
        let box = CGRect(x: at.x - extent.width / 2 - size * 0.35, y: at.y - extent.height / 2, width: extent.width + size * 0.7, height: extent.height)
        capsule(box, corner: size * 0.3, CityMapTones.colour(CityMapTones.paper, alpha: 0.92), context)
        draw(string, at: CGPoint(x: at.x - extent.width / 2, y: at.y - extent.height / 2), context)
    }

    static func capsule(_ box: CGRect, corner: CGFloat, _ fill: CGColor, _ context: CGContext) {
        context.setFillColor(fill)
        context.addPath(CGPath(roundedRect: box, cornerWidth: corner, cornerHeight: corner, transform: nil))
        context.fillPath()
    }

    static func draw(_ string: NSAttributedString, at: CGPoint, _ context: CGContext) {
        UIGraphicsPushContext(context)
        string.draw(at: at)
        UIGraphicsPopContext()
    }
}

struct CityMapStamp {
    var image: UIImage
    var foot: CGPoint

    private static func made(_ frame: CGRect, _ draw: (CGContext) -> Void) -> CityMapStamp {
        let image: UIImage = UIGraphicsImageRenderer(size: frame.size).image { (renderer: UIGraphicsImageRendererContext) in
            renderer.cgContext.translateBy(x: -frame.minX, y: -frame.minY)
            draw(renderer.cgContext)
        }
        return CityMapStamp(image: image, foot: CGPoint(x: -frame.minX, y: -frame.minY))
    }

    @MainActor static func of(_ callout: CityMapCallout) -> CityMapStamp? {
        switch callout.kind {
        case .name: return name(callout.text, size: 15, angle: 0)
        case .street(let angle): return name(callout.text, size: 12, angle: CGFloat(angle))
        case .price(let able, let chosen, let tone): return price(callout.text, able: able, chosen: chosen, tone: tone)
        case .own(let own): return bubble(own, name: callout.text)
        case .ownDot: return dot()
        case .note(.plaque): return plaque(callout.text)
        case .note(let tone): return note(callout.text, tone)
        case .jam: return pill("\u{26A0}\u{FE0E} " + callout.text, CityMapTones.stop, lift: 30)
        case .job: return nil
        }
    }

    private static func name(_ text: String, size: CGFloat, angle: CGFloat) -> CityMapStamp {
        let string: NSAttributedString = CityMapInk.string(text, size: size, CityMapTones.paper)
        let halo: NSAttributedString = CityMapInk.string(text, size: size, CityMapTones.ink)
        let extent: CGSize = string.size()
        let wide: CGFloat = extent.width * abs(cos(angle)) + extent.height * abs(sin(angle)) + 6
        let tall: CGFloat = extent.width * abs(sin(angle)) + extent.height * abs(cos(angle)) + 6
        return made(CGRect(x: -wide / 2, y: -tall / 2, width: wide, height: tall)) { (context: CGContext) in
            context.rotate(by: angle)
            let at = CGPoint(x: -extent.width / 2, y: -extent.height / 2)
            context.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: CityMapTones.colour(CityMapTones.ink, alpha: 0.9))
            for (dx, dy) in [(-1.0, 0.0), (1.0, 0.0), (0.0, -1.0), (0.0, 1.0)] { CityMapInk.draw(halo, at: CGPoint(x: at.x + CGFloat(dx), y: at.y + CGFloat(dy)), context) }
            context.setShadow(offset: .zero, blur: 0, color: nil)
            CityMapInk.draw(string, at: at, context)
        }
    }

    private static func pill(_ text: String, _ hex: UInt32, lift: CGFloat) -> CityMapStamp {
        let string: NSAttributedString = CityMapInk.string(text, size: 13, hex)
        let extent: CGSize = string.size()
        let box = CGRect(x: -extent.width / 2 - 10, y: -lift, width: extent.width + 20, height: 27)
        return made(box) { (context: CGContext) in
            CityMapInk.capsule(box, corner: box.height / 2, CityMapTones.colour(CityMapTones.paper), context)
            CityMapInk.draw(string, at: CGPoint(x: box.midX - extent.width / 2, y: box.midY - extent.height / 2), context)
        }
    }

    private static func price(_ text: String, able: Bool, chosen: Bool, tone verdict: Int?) -> CityMapStamp {
        let words: [String] = text.split(separator: " ", maxSplits: 1).map(String.init)
        let led: Bool = words.count == 2 && (words[0] == "Rent" || words[0] == "Buy")
        let judged: UInt32? = verdict.map { $0 == 0 ? CityMapTones.sign : $0 == 1 ? CityMapTones.usualInk : CityMapTones.stop }
        let tone: UInt32 = chosen ? CityMapTones.ink : judged ?? (able ? CityMapTones.sign : CityMapTones.quiet)
        let line = NSMutableAttributedString()
        if led { line.append(CityMapInk.string(words[0] + " ", size: 13, chosen ? CityMapTones.ink : CityMapTones.quiet)) }
        line.append(CityMapInk.string(led ? words[1] : text, size: 13, tone))
        let extent: CGSize = line.size()
        let box = CGRect(x: -extent.width / 2 - 11, y: -36, width: extent.width + 22, height: 29)
        let fill: CGColor = CityMapTones.colour(chosen ? CityMapTones.glassLit : CityMapTones.card)
        return made(CGRect(x: box.minX - 4, y: box.minY - 2, width: box.width + 8, height: 40)) { (context: CGContext) in
            context.setShadow(offset: CGSize(width: 0, height: 2), blur: 4, color: CityMapTones.colour(CityMapTones.ink, alpha: 0.35))
            pointer(box, fill, context)
            CityMapInk.capsule(box, corner: box.height / 2, fill, context)
            context.setShadow(offset: .zero, blur: 0, color: nil)
            CityMapInk.draw(line, at: CGPoint(x: box.midX - extent.width / 2, y: box.midY - extent.height / 2), context)
        }
    }

    private static func pointer(_ box: CGRect, _ fill: CGColor, _ context: CGContext) {
        context.setFillColor(fill)
        context.beginPath()
        context.move(to: CGPoint(x: box.midX - 6, y: box.maxY - 1))
        context.addLine(to: CGPoint(x: box.midX + 6, y: box.maxY - 1))
        context.addLine(to: CGPoint(x: box.midX, y: box.maxY + 6))
        context.closePath()
        context.fillPath()
    }

    private static func dot() -> CityMapStamp {
        made(CGRect(x: -6, y: -6, width: 12, height: 12)) { (context: CGContext) in
            context.setFillColor(CityMapTones.colour(CityMapTones.lineYellow))
            context.fillEllipse(in: CGRect(x: -6, y: -6, width: 12, height: 12))
            context.setFillColor(CityMapTones.colour(CityMapTones.sign))
            context.fillEllipse(in: CGRect(x: -3.6, y: -3.6, width: 7.2, height: 7.2))
        }
    }

    private static func note(_ text: String, _ tone: CityMapTagRead.Tone) -> CityMapStamp {
        switch tone {
        case .good: return pill(text, CityMapTones.sign, lift: 58)
        case .bad: return pill(text, CityMapTones.stop, lift: 58)
        case .plaque, .info: return pill(text, CityMapTones.ink, lift: 58)
        case .resource: return resource(text)
        }
    }

    private static func resource(_ text: String) -> CityMapStamp {
        let label: CityMapStamp = pill(text, CityMapTones.sign, lift: 58)
        let zone = CGRect(x: -90, y: -30, width: 180, height: 100)
        let named = CGRect(x: -label.foot.x, y: -label.foot.y, width: label.image.size.width, height: label.image.size.height)
        return made(zone.union(named).insetBy(dx: -1, dy: -1)) { (context: CGContext) in
            context.setFillColor(CityMapTones.colour(CityMapTones.go, alpha: 0.18))
            context.fillEllipse(in: zone)
            context.setStrokeColor(CityMapTones.colour(CityMapTones.paper, alpha: 0.6))
            context.setLineWidth(1)
            context.strokeEllipse(in: zone)
            UIGraphicsPushContext(context)
            label.image.draw(in: named)
            UIGraphicsPopContext()
        }
    }

    private static func plaque(_ text: String) -> CityMapStamp {
        let title: NSAttributedString = CityMapInk.string("STREET OF THE MONTH", size: 9, CityMapTones.ink)
        let street: NSAttributedString = CityMapInk.string(text.components(separatedBy: ": ").last ?? text, size: 15, CityMapTones.ink)
        let wide: CGFloat = max(title.size().width, street.size().width) + 24
        let box = CGRect(x: -wide / 2, y: -74, width: wide, height: 46)
        return made(CGRect(x: box.minX - 1, y: box.minY - 1, width: wide + 2, height: 75)) { (context: CGContext) in
            context.setFillColor(CityMapTones.colour(CityMapTones.ink))
            context.fill(CGRect(x: -1.5, y: box.maxY, width: 3, height: -box.maxY))
            context.addPath(CGPath(roundedRect: box, cornerWidth: 8, cornerHeight: 8, transform: nil))
            context.setFillColor(CityMapTones.colour(CityMapTones.lineYellow))
            context.setStrokeColor(CityMapTones.colour(CityMapTones.ink))
            context.setLineWidth(1.4)
            context.drawPath(using: .fillStroke)
            CityMapInk.draw(title, at: CGPoint(x: box.midX - title.size().width / 2, y: box.minY + 8), context)
            CityMapInk.draw(street, at: CGPoint(x: box.midX - street.size().width / 2, y: box.minY + 21), context)
        }
    }

    @MainActor private static func bubble(_ own: CityMapOwn, name: String) -> CityMapStamp? {
        let renderer = ImageRenderer(content: CityOwnBubble(own: own, name: name))
        renderer.scale = UIScreen.main.scale
        guard let image = renderer.uiImage else { return nil }
        return CityMapStamp(image: image, foot: CGPoint(x: image.size.width / 2, y: image.size.height))
    }
}

struct CityOwnBubble: View {
    var own: CityMapOwn
    var name: String

    var body: some View {
        let shape = Capsule()
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.xs) {
                face
                Text(name).mbFace(14, 800, CityMapGlass.dark).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, MB.Space.s)
            .frame(height: 34)
            .background(shape.fill(CityMapGlass.card))
            .overlay(shape.strokeBorder(CityMapGlass.gold, lineWidth: 2.6))
            CityOwnPointer().fill(CityMapGlass.gold).frame(width: 12, height: 8)
        }
    }

    @ViewBuilder private var face: some View {
        if case .business(let company?) = own {
            LogoTile(logoID: company.logoID, tradeID: company.trade, hue: company.hue, mark: company.mark, size: 24, still: true)
        } else if own == .home {
            MBIconView(.home, size: MB.Icon.m, color: CityMapGlass.sign)
        }
    }
}

struct CityOwnPointer: Shape {
    func path(in rect: CGRect) -> Path {
        Path { (path: inout Path) in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
