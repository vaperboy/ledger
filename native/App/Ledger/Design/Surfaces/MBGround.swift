import SwiftUI
import UIKit

/// A small deterministic generator (SplitMix64) so seeded pictures are the same on every launch.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension MBDayPhase {
    /// Opacity of the top glow; an accent's light tint uses the same value.
    var topGlowOpacity: Double {
        switch self {
        case .morning: return 0.18
        case .day: return 0.16
        case .evening: return 0.14
        case .night: return 0.10
        case .dawn: return 0.24
        }
    }
}

private struct MBScreenBackgroundKey: EnvironmentKey {
    static let defaultValue: MBSkinItem? = nil
}

extension EnvironmentValues {
    var mbScreenBackground: MBSkinItem? {
        get { self[MBScreenBackgroundKey.self] }
        set { self[MBScreenBackgroundKey.self] = newValue }
    }
}

/// The warm black ground of every screen: two soft glows, gold specks and an optional company picture.
struct MBGround: View {
    var phase: MBDayPhase = .day
    var accent: MBAccent? = nil
    var backdropID: String = ""
    var background: MBSkinItem? = nil

    @Environment(\.screenBackdropID) private var inheritedBackdrop
    @Environment(\.mbScreenBackground) private var equippedBackground

    init(phase: MBDayPhase = .day, accent: MBAccent? = nil, backdropID: String = "", background: MBSkinItem? = nil) {
        self.phase = phase
        self.accent = accent
        self.backdropID = backdropID
        self.background = background
    }

    /// 40 specks drawn once into a picture; the ground only scales it.
    @MainActor static let specks: Image = {
        var rng = SeededRandom(seed: 7)
        let canvas = Canvas { context, size in
            for _ in 0..<40 {
                let x = Double.random(in: 0...size.width, using: &rng)
                let y = Double.random(in: 0...size.height, using: &rng)
                let r = Double.random(in: 0.37...0.94, using: &rng)
                let o = Double.random(in: 0.10...0.42, using: &rng)
                let warm = Double.random(in: 0..<1, using: &rng) < 0.7
                let color = warm ? MB.brassHi : Color(hex: 0xFFF4DC)
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(o)))
            }
        }
        .frame(width: 390, height: 844)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = UIScreen.main.scale
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage())
    }()

    private var topColor: Color { accent.map { $0.light.opacity(phase.topGlowOpacity) } ?? phase.topGlow }
    private var pictureID: String { backdropID.isEmpty ? inheritedBackdrop : backdropID }

    private var equippedArt: MBArtKey? {
        let item = background ?? equippedBackground
        guard let item, item.id != MBSkinCatalog.defaultBackground.id else { return nil }
        return item.art
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .top) {
                MB.ground
                if let art = equippedArt {
                    MBArt(art)
                        .frame(width: w, height: h)
                        .clipped()
                        .saturation(0.9)
                        .colorMultiply(Color(white: 0.55))
                }
                glow(topColor, width: 300, height: 190, x: w / 2, y: -30)
                if let bottom = phase.bottomGlow {
                    glow(bottom, width: 260, height: 160, x: w / 2, y: h * 0.83)
                }
                Self.specks
                    .resizable()
                    .frame(width: w, height: h)
                if !pictureID.isEmpty {
                    MBArt(.file("backdrop." + pictureID))
                        .frame(width: w, height: w * 0.6)
                        .clipped()
                        .overlay(MB.ground.opacity(0.62))
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6), .init(color: .clear, location: 1)],
                                             startPoint: .top, endPoint: .bottom))
                }
                if let overlay = phase.overlay { overlay }
            }
            .frame(width: w, height: h)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// An ellipse of colour fading to clear at 70% of its radius, centred on a point.
    private func glow(_ color: Color, width: CGFloat, height: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(stops: [.init(color: color, location: 0), .init(color: .clear, location: 0.7)],
                                 center: .center, startRadius: 0, endRadius: width / 2))
            .frame(width: width, height: width)
            .scaleEffect(x: 1, y: height / width)
            .position(x: x, y: y)
    }
}
