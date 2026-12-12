import SwiftUI
import Simulation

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

private struct MBCompanyBackdropKey: EnvironmentKey {
    static let defaultValue: SeasonReward? = nil
}

extension EnvironmentValues {
    var mbCompanyBackdrop: SeasonReward? {
        get { self[MBCompanyBackdropKey.self] }
        set { self[MBCompanyBackdropKey.self] = newValue }
    }
}

struct MBGround: View {
    var phase: MBDayPhase = .day
    var background: MBSkinItem? = nil
    var hero: SeasonReward? = nil

    @Environment(\.mbTheme) private var equippedTheme
    @Environment(\.mbCompanyBackdrop) private var companyBackdrop

    private static func drawSpecks(_ context: GraphicsContext, _ size: CGSize) {
        var rng = SeededRandom(seed: 7)
        let sx = size.width / 390
        let sy = size.height / 844
        for _ in 0..<40 {
            let x = Double.random(in: 0...390, using: &rng) * sx
            let y = Double.random(in: 0...844, using: &rng) * sy
            let r = Double.random(in: 0.37...0.94, using: &rng)
            let o = Double.random(in: 0.10...0.42, using: &rng)
            let warm = Double.random(in: 0..<1, using: &rng) < 0.7
            let color = warm ? MB.brassHi : MB.brassSpark
            context.fill(Path(ellipseIn: CGRect(x: x - r * sx, y: y - r * sy, width: r * 2 * sx, height: r * 2 * sy)), with: .color(color.opacity(o)))
        }
    }


    private var theme: MBTheme {
        if let background { return MBTheme.resolve(backgroundID: background.id) }
        return equippedTheme
    }

    private var screenArt: SeasonReward? {
        if background == nil, let companyBackdrop { return companyBackdrop }
        return theme.background
    }

    var body: some View {
        let look: MBTheme = theme
        let art: SeasonReward? = screenArt
        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .top) {
                look.ground
                if let art {
                    BackdropPicture(reward: art, tall: true)
                        .frame(width: w, height: h)
                        .scaleEffect(1.12)
                        .blur(radius: look.blur)
                        .frame(width: w, height: h)
                        .clipped()
                        .id(art.id)
                    look.ground.opacity(look.darken)
                    LinearGradient(colors: [look.ground.opacity(0), look.ground.opacity(0.3)], startPoint: .top, endPoint: .bottom)
                }
                glow(phase.topGlow, width: 300, height: 190, x: w / 2, y: -30)
                if let bottom = phase.bottomGlow {
                    glow(bottom, width: 260, height: 160, x: w / 2, y: h * 0.83)
                }
                if art == nil {
                    Canvas { context, size in Self.drawSpecks(context, size) }
                        .frame(width: w, height: h)
                }
                if let hero {
                    BackdropHero(reward: hero, width: w, height: h)
                }
                if let overlay = phase.overlay { overlay }
            }
            .frame(width: w, height: h)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, width: CGFloat, height: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(stops: [.init(color: color, location: 0), .init(color: .clear, location: 0.7)],
                                 center: .center, startRadius: 0, endRadius: width / 2))
            .frame(width: width, height: width)
            .scaleEffect(x: 1, y: height / width)
            .position(x: x, y: y)
    }
}

struct BackdropHero: View {
    var reward: SeasonReward
    var width: CGFloat
    var height: CGFloat

    private var bandHeight: CGFloat { min(height * 0.56, width * 1.02) }

    var body: some View {
        ZStack(alignment: .top) {
            BackdropPicture(reward: reward)
                .frame(width: width, height: bandHeight)
                .scaleEffect(1.08)
                .blur(radius: 8)
                .frame(width: width, height: bandHeight)
                .clipped()
            LinearGradient(stops: [.init(color: MB.shadowInk.opacity(0.55), location: 0), .init(color: MB.shadowInk.opacity(0.45), location: 0.3),
                                   .init(color: MB.ground.opacity(0.5), location: 0.62), .init(color: MB.ground.opacity(0.7), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: bandHeight)
        }
        .frame(width: width, height: bandHeight)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
    }
}
