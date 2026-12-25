import SwiftUI
import UIKit

enum MBStoreTone {
    static let navy = Color(hex: 0x0A1220)
    static let shelf = Color(hex: 0x141E30)
    static let raised = Color(hex: 0x1C2940)
    static let well = Color(hex: 0x24405F)
    static let ink = Color(hex: 0xFFFFFF)
    static let soft = Color(hex: 0xC3D3E2)
    static let faint = Color(hex: 0xA9BACB)
    static let gold = Color(hex: 0xFFC93C)
    static let goldHi = Color(hex: 0xFFD96B)
    static let goldLo = Color(hex: 0xFFBE1F)
    static let goldInk = Color(hex: 0x241800)
    static let urgent = Color(hex: 0xFFB9A6)
    static let goldBandTop = Color(hex: 0x6B4300)
    static let goldBandBottom = Color(hex: 0x2A1A00)
    static let goldRay = Color(hex: 0xFFCD5A)
    static let passStart = Color(hex: 0x4B1FA8)
    static let passEnd = Color(hex: 0x86246F)
    static let lookTop = Color(hex: 0x2B1257)
    static let lookRay = Color(hex: 0xC48CFF)
    static let revealGround = Color(hex: 0x05070D)
    static let dealTop = Color(hex: 0x0D4640)
    static let dealRay = Color(hex: 0x4FE0C0)
    static let outfitTop = Color(hex: 0x531736)
    static let outfitRay = Color(hex: 0xFF8FB1)
    static let backdropTop = Color(hex: 0x0E3A5E)
    static let backdropRay = Color(hex: 0x6FC3FF)
    static let boxTop = Color(hex: 0x521A12)
    static let boxRay = Color(hex: 0xFF9461)
    static let moneyTop = Color(hex: 0x14432A)
    static let moneyRay = Color(hex: 0x7BE495)
    static let matchTop = Color(hex: 0x35205F)
    static let matchRay = Color(hex: 0x9C8CFF)
    static let collectionTop = Color(hex: 0x4A3A0C)
    static let collectionRay = Color(hex: 0xE8D36A)
    static let planTop = Color(hex: 0x3A2E0E)
    static let planRay = Color(hex: 0xF2D27A)

    static let radius: CGFloat = 20
    static let tileRadius: CGFloat = 16
    static let sheetRadius: CGFloat = 28
    static let gap: CGFloat = 10
    static let side: CGFloat = 20
}

enum MBStoreFace {
    case hero, title, section, price, name, body, note, button

    var size: CGFloat {
        switch self {
        case .hero: return 34
        case .title: return 25
        case .section: return 20
        case .price: return 17
        case .name: return 16
        case .body: return 15
        case .note: return 13
        case .button: return 18
        }
    }

    var weight: CGFloat {
        switch self {
        case .hero, .title: return 800
        case .section, .price, .button: return 700
        case .name: return 600
        case .body, .note: return 500
        }
    }

    var family: MBFontFamily {
        switch self {
        case .hero, .title, .section: return .bricolage
        default: return .figtree
        }
    }

    var style: UIFont.TextStyle {
        switch self {
        case .hero: return .largeTitle
        case .title: return .title1
        case .section: return .title3
        case .price, .name, .button: return .headline
        case .body: return .body
        case .note: return .footnote
        }
    }
}

private struct MBStoreTextModifier: ViewModifier {
    var face: MBStoreFace
    var color: Color
    @Environment(\.dynamicTypeSize) private var type

    func body(content: Content) -> some View {
        content
            .font(MBFont.custom(size: face.size, weight: face.weight, figure: false, relativeTo: face.style, type: type, family: face.family))
            .foregroundStyle(color)
    }
}

extension View {
    func storeText(_ face: MBStoreFace, _ color: Color = MBStoreTone.ink) -> some View {
        modifier(MBStoreTextModifier(face: face, color: color))
    }

    func storeTile(fill: Color = MBStoreTone.raised, edge: Color? = nil, glow: Bool = false, radius: CGFloat = MBStoreTone.radius) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(fill))
            .clipShape(shape)
            .overlay { if let edge { shape.strokeBorder(edge, lineWidth: 2) } }
            .shadow(color: glow ? (edge ?? MBStoreTone.gold).opacity(0.55) : .clear, radius: glow ? 12 : 0)
            .contentShape(shape)
    }
}

struct MBStoreGoldButtonStyle: ButtonStyle {
    var wide: Bool = false
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .storeText(.button, MBStoreTone.goldInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, MBStoreTone.side)
            .padding(.vertical, MB.Space.snug)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: height)
            .background(Capsule().fill(LinearGradient(colors: [MBStoreTone.goldHi, MBStoreTone.goldLo], startPoint: .top, endPoint: .bottom)))
            .mbSheen(cornerRadius: height / 2)
            .shadow(color: MBStoreTone.goldLo.opacity(enabled ? 0.35 : 0), radius: 12, y: 6)
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .contentShape(Capsule())
            .mbPressSource(configuration.isPressed, radius: height / 2)
    }
}

struct MBStoreQuietButtonStyle: ButtonStyle {
    var wide: Bool = false
    var height: CGFloat = 48
    var fill: Color = MBStoreTone.raised
    var ink: Color = MBStoreTone.ink
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .storeText(.name, ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.snug)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: height)
            .background(Capsule().fill(fill))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .contentShape(Capsule())
            .mbPressSource(configuration.isPressed, radius: height / 2)
    }
}

@MainActor
enum MBStoreLoop {
    static func runs(visible: Bool, tabActive: Bool, ambient: MBAmbient) -> Bool {
        visible && tabActive && ambient.loops && ambient.sceneActive && !ambient.covered && !ambient.dayTurning
    }
}

struct MBStoreRays: View {
    var color: Color
    var size: CGFloat
    var strength: Double = 0.45

    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbTabActive) private var tabActive
    @State private var visible = false
    @State private var turned = false

    @MainActor private static let picture: UIImage = {
        let side: CGFloat = 400
        let canvas = Canvas { (context: inout GraphicsContext, size: CGSize) in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            for start in stride(from: 0.0, to: 360.0, by: 20.0) {
                var wedge = Path()
                wedge.move(to: centre)
                wedge.addArc(center: centre, radius: side / 2, startAngle: .degrees(start), endAngle: .degrees(start + 7), clockwise: false)
                wedge.closeSubpath()
                context.fill(wedge, with: .color(.white))
            }
        }
        .frame(width: side, height: side)
        .mask(RadialGradient(colors: [.black, .black.opacity(0.6), .clear], center: .center, startRadius: side * 0.06, endRadius: side * 0.34))
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 2
        return renderer.uiImage ?? UIImage()
    }()

    private var running: Bool { MBStoreLoop.runs(visible: visible, tabActive: tabActive, ambient: ambient) }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .overlay { rays }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var rays: some View {
        Image(uiImage: Self.picture)
            .renderingMode(.template)
            .resizable()
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .rotationEffect(.degrees(turned ? 360 : 0))
            .opacity(strength)
            .onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .onChange(of: running, initial: true) { _, on in turn(on) }
    }

    private func turn(_ on: Bool) {
        guard on else {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { turned = false }
            return
        }
        withAnimation(MBMotion.cycle(60)) { turned = true }
    }
}

struct MBStoreSnow: View {
    var height: CGFloat

    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbTabActive) private var tabActive
    @State private var visible = false

    static let side: CGFloat = 560
    static let tile: CGFloat = 420
    static let flakes: Int = 44

    @MainActor private static let picture: UIImage = {
        let dots: [(box: CGRect, strength: Double)] = (0..<flakes).map { (i: Int) -> (box: CGRect, strength: Double) in
            (box: box(i), strength: 0.35 + part(i, 0.4142) * 0.5)
        }
        let canvas = Canvas { (context: inout GraphicsContext, _: CGSize) in
            for dot in dots {
                context.fill(Path(ellipseIn: dot.box), with: .color(.white.opacity(dot.strength)))
            }
        }
        .frame(width: side, height: tile)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 2
        return renderer.uiImage ?? UIImage()
    }()

    private static func part(_ i: Int, _ step: Double) -> Double {
        (Double(i + 1) * step).truncatingRemainder(dividingBy: 1)
    }

    static func box(_ i: Int) -> CGRect {
        let edge: CGFloat = 3
        let reach: CGFloat = 1 + CGFloat(part(i, 0.7321)) * 1.8
        let x: CGFloat = edge + CGFloat(part(i, 0.754877)) * (side - 2 * edge)
        let y: CGFloat = edge + CGFloat(part(i, 0.569840)) * (tile - 2 * edge)
        return CGRect(x: x - reach, y: y - reach, width: reach * 2, height: reach * 2)
    }

    private var running: Bool { MBStoreLoop.runs(visible: visible, tabActive: tabActive, ambient: ambient) }

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay(alignment: .top) {
                ZStack(alignment: .top) {
                    MBStoreSnowSheet(picture: Self.picture, seconds: 34, running: running).opacity(0.6)
                    MBStoreSnowSheet(picture: Self.picture, seconds: 22, running: running).scaleEffect(x: -1).opacity(0.85)
                }
                .fixedSize()
            }
            .clipped()
            .onScrollVisibilityChange(threshold: 0.05) { visible = $0 }
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MBStoreSnowSheet: View {
    var picture: UIImage
    var seconds: Double
    var running: Bool
    @State private var fallen = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { (_: Int) in
                Image(uiImage: picture).resizable().frame(width: MBStoreSnow.side, height: MBStoreSnow.tile)
            }
        }
        .offset(y: fallen ? 0 : -MBStoreSnow.tile)
        .onChange(of: running, initial: true) { _, on in fall(on) }
    }

    private func fall(_ on: Bool) {
        guard on else {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { fallen = false }
            return
        }
        withAnimation(MBMotion.cycle(seconds)) { fallen = true }
    }
}
