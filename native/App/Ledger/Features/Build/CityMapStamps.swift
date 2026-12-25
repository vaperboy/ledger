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
        case .name: return name(callout.text)
        case .price(let plot): return price(callout.text, plot: plot)
        case .own(let own): return bubble(own)
        case .ownDot: return dot()
        case .verdict(let good): return verdict(good)
        case .note(.plaque): return plaque(callout.text)
        case .note(let tone): return note(callout.text, tone)
        case .jam: return pill("\u{26A0}\u{FE0E} " + callout.text, CityMapTones.stop, lift: 30)
        case .job: return nil
        }
    }

    private static func name(_ text: String) -> CityMapStamp {
        let size: CGSize = CityMapInk.string(text, size: 13, CityMapTones.ink).size()
        return made(CGRect(x: -size.width / 2 - 6, y: -size.height / 2 - 1, width: size.width + 12, height: size.height + 2)) { (context: CGContext) in
            CityMapInk.word(text, at: .zero, size: 13, context)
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

    private static func price(_ text: String, plot: Bool) -> CityMapStamp {
        let hex: UInt32 = plot ? CityMapTones.sign : CityMapTones.ink
        let string: NSAttributedString = CityMapInk.string(text, size: 13, hex)
        let extent: CGSize = string.size()
        let box = CGRect(x: -extent.width / 2 - 17, y: -30, width: extent.width + 34, height: 27)
        return made(box) { (context: CGContext) in
            CityMapInk.capsule(box, corner: box.height / 2, CityMapTones.colour(CityMapTones.paper), context)
            let post = CGPoint(x: box.minX + 10, y: box.midY)
            context.setStrokeColor(CityMapTones.colour(hex))
            context.setLineWidth(1.4)
            context.stroke(CGRect(x: post.x - 3.5, y: post.y - 5, width: 7, height: 5))
            context.strokeLineSegments(between: [post, CGPoint(x: post.x, y: post.y + 5.5)])
            CityMapInk.draw(string, at: CGPoint(x: box.minX + 19, y: box.midY - extent.height / 2), context)
        }
    }

    private static func dot() -> CityMapStamp {
        made(CGRect(x: -6, y: -6, width: 12, height: 12)) { (context: CGContext) in
            context.setFillColor(CityMapTones.colour(CityMapTones.lineYellow))
            context.fillEllipse(in: CGRect(x: -6, y: -6, width: 12, height: 12))
            context.setFillColor(CityMapTones.colour(CityMapTones.sign))
            context.fillEllipse(in: CGRect(x: -3.6, y: -3.6, width: 7.2, height: 7.2))
        }
    }

    private static func verdict(_ good: Bool) -> CityMapStamp {
        made(CGRect(x: -9, y: -9, width: 18, height: 18)) { (context: CGContext) in
            context.setFillColor(CityMapTones.colour(good ? CityMapTones.sign : CityMapTones.stop))
            context.fillEllipse(in: CGRect(x: -9, y: -9, width: 18, height: 18))
            context.setStrokeColor(CityMapTones.colour(CityMapTones.paper))
            context.setLineWidth(2.2)
            context.setLineCap(.round)
            if good {
                context.move(to: CGPoint(x: -4, y: 0))
                context.addLine(to: CGPoint(x: -1, y: 3))
                context.addLine(to: CGPoint(x: 4, y: -3))
            } else {
                context.move(to: CGPoint(x: -3.4, y: -3.4))
                context.addLine(to: CGPoint(x: 3.4, y: 3.4))
                context.move(to: CGPoint(x: 3.4, y: -3.4))
                context.addLine(to: CGPoint(x: -3.4, y: 3.4))
            }
            context.strokePath()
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

    @MainActor private static func bubble(_ own: CityMapOwn) -> CityMapStamp? {
        let renderer = ImageRenderer(content: CityOwnBubble(own: own))
        renderer.scale = UIScreen.main.scale
        guard let image = renderer.uiImage else { return nil }
        return CityMapStamp(image: image, foot: CGPoint(x: image.size.width / 2, y: image.size.height))
    }
}

struct CityOwnBubble: View {
    var own: CityMapOwn

    private var icon: MBIcon {
        switch own {
        case .home: return .home
        case .business: return .storefront
        case .site: return .projects
        case .place: return .building
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous)
        VStack(spacing: 0) {
            Group {
                if case .business(let company?) = own {
                    LogoTile(logoID: company.logoID, tradeID: company.trade, hue: company.hue, mark: company.mark, size: 30, still: true)
                } else {
                    MBIconView(icon, size: MB.Icon.l, color: CityMapGlass.sign)
                }
            }
            .frame(width: 34, height: 34)
            .background(shape.fill(CityMapGlass.paper))
            .clipShape(shape)
            .overlay(shape.strokeBorder(CityMapGlass.gold, lineWidth: 2.6))
            CityOwnPointer().fill(CityMapGlass.gold).frame(width: 12, height: 8)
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

enum CityMapWash {
    static func picture(_ scene: CityMapScene, calm: CityMapCalm = .bundled) -> CGImage? {
        let cells: [CityMapHeat] = scene.heat.filter { $0.value >= calm.good || $0.value < calm.bad }
        guard !cells.isEmpty else { return nil }
        let scale: CGFloat = min(0.125, CityMapOverview.longest / max(scene.size.width, scene.size.height, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: (scene.size.width * scale).rounded(.up), height: (scene.size.height * scale).rounded(.up))
        return UIGraphicsImageRenderer(size: size, format: format).image { (renderer: UIGraphicsImageRendererContext) in
            let context: CGContext = renderer.cgContext
            context.scaleBy(x: size.width / scene.size.width, y: size.height / scene.size.height)
            for cell in cells {
                let tone: CGColor = CityMapTones.colour(cell.value >= calm.good ? CityMapTones.go : CityMapTones.stop, alpha: calm.washAlpha)
                guard let clear = tone.copy(alpha: 0),
                      let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [tone, clear] as CFArray, locations: [0, 1]) else { continue }
                context.saveGState()
                context.translateBy(x: cell.at.x, y: cell.at.y)
                context.scaleBy(x: 1, y: 0.5)
                context.drawRadialGradient(shade, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: CGFloat(calm.washRadius), options: [])
                context.restoreGState()
            }
        }.cgImage
    }

    static func strength(_ detail: CityMapDetail, selected: Bool, calm: CityMapCalm = .bundled) -> Float {
        selected ? calm.washSelected : detail == .city ? calm.washFar : 1
    }
}
