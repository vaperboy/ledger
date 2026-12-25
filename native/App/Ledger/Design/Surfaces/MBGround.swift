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

private struct MBScreenBackgroundKey: EnvironmentKey {
    static let defaultValue: MBSkinItem? = nil
}

enum MBPlaceGround: Equatable {
    case picture(MBArtKey)
    case phone
    case plain(Color)
    case room(CompanyFace)
}

private struct MBPlaceGroundKey: EnvironmentKey {
    static let defaultValue: MBPlaceGround? = nil
}

private struct MBCompanyBackdropKey: EnvironmentKey {
    static let defaultValue: SeasonReward? = nil
}

extension EnvironmentValues {
    var mbScreenBackground: MBSkinItem? {
        get { self[MBScreenBackgroundKey.self] }
        set { self[MBScreenBackgroundKey.self] = newValue }
    }

    var mbPlaceGround: MBPlaceGround? {
        get { self[MBPlaceGroundKey.self] }
        set { self[MBPlaceGroundKey.self] = newValue }
    }

    var mbCompanyBackdrop: SeasonReward? {
        get { self[MBCompanyBackdropKey.self] }
        set { self[MBCompanyBackdropKey.self] = newValue }
    }
}

struct MBGround: View {
    var phase: MBDayPhase = .day
    var background: MBSkinItem? = nil
    var hero: SeasonReward? = nil
    var textDepth: CGFloat = 0
    var crop: Alignment = .center

    static let companyTextDepth: CGFloat = 150

    @Environment(\.mbScreenBackground) private var equippedBackground
    @Environment(\.mbCompanyBackdrop) private var companyBackdrop
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbPlaceGround) private var equippedPlace
    @Environment(\.mbAccent) private var accent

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
            let color = warm ? MB.brassHi : Color(hex: 0xFFF4DC)
            context.fill(Path(ellipseIn: CGRect(x: x - r * sx, y: y - r * sy, width: r * 2 * sx, height: r * 2 * sy)), with: .color(color.opacity(o)))
        }
    }


    private var placeGround: MBPlaceGround? { background == nil ? equippedPlace : nil }

    private var usesCompanyBackdrop: Bool { background == nil && companyBackdrop != nil }

    private var scrimDepth: CGFloat {
        if textDepth > 0 { return textDepth }
        return usesCompanyBackdrop ? Self.companyTextDepth : 0
    }

    private var screenItem: MBSkinItem { background ?? equippedBackground ?? EquippedCosmetics.screenBackground }

    private var screenArt: SeasonReward? {
        if background == nil, let companyBackdrop { return companyBackdrop }
        let item: MBSkinItem = screenItem
        guard let r = SeasonRewards.item(item.id) else { return nil }
        #if canImport(UIKit)
        if item.id == MBSkinCatalog.defaultBackground.id && CosmeticArt.tallSource(r) == nil { return nil }
        #endif
        return r
    }

    private var showsPicture: Bool {
        if case .picture = placeGround { return true }
        return false
    }

    var body: some View {
        if case .room(let face) = placeGround {
            CompanyHeaderGround(face: face, dimmed: false).allowsHitTesting(false)
        } else if case .plain(let colour) = placeGround {
            colour.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        } else if !showsPicture && (palette.isPhone || placeGround == .phone) {
            phoneGround
        } else {
            gameGround
        }
    }

    private var phoneGround: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                palette.look.ground
                if palette.look.glows {
                    glow(accent.color.opacity(MBPhoneGlass.topGlow), width: geo.size.width * 1.7, height: geo.size.width * 1.34, x: geo.size.width / 2, y: geo.safeAreaInsets.top + MB.Space.xxl)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var gameGround: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .top) {
                MB.ground
                if case .picture(let art) = placeGround {
                    MBAppLook.phoneHome.ground
                    MBArt(art)
                        .frame(width: w, height: h)
                        .clipped()
                } else if let art = screenArt {
                    BackdropPicture(reward: art, tall: true, crop: crop)
                        .frame(width: w, height: h)
                        .id(art.id)
                    if let player = palette.player, !usesCompanyBackdrop {
                        player.panel
                    } else if usesCompanyBackdrop {
                        LinearGradient(stops: [.init(color: MB.ground.opacity(0.18), location: 0), .init(color: MB.ground.opacity(0.34), location: 0.45),
                                               .init(color: MB.ground.opacity(0.62), location: 1)], startPoint: .top, endPoint: .bottom)
                    } else {
                        MB.ground.opacity(MBBackgroundDim.strength(for: screenItem.id))
                    }
                }
                if placeGround == nil && palette.player == nil { glow(phase.topGlow, width: 300, height: 190, x: w / 2, y: -30) }
                if placeGround == nil, palette.player == nil, let bottom = phase.bottomGlow {
                    glow(bottom, width: 260, height: 160, x: w / 2, y: h * 0.83)
                }
                if screenArt == nil && placeGround == nil {
                    if let player = palette.player { player.ground }
                }
                if screenArt == nil && placeGround == nil && palette.player == nil {
                    Canvas { context, size in Self.drawSpecks(context, size) }
                        .frame(width: w, height: h)
                }
                if let hero, placeGround == nil {
                    BackdropHero(reward: hero, width: w, height: h)
                }
                if scrimDepth > 0 && (screenArt != nil || hero != nil) {
                    MBTextScrim().frame(width: w, height: scrimDepth + MBTextScrim.fade)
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
            LinearGradient(stops: [.init(color: MB.shadowInk.opacity(0.42), location: 0), .init(color: MB.shadowInk.opacity(0), location: 0.3),
                                   .init(color: MB.ground.opacity(0.08), location: 0.62), .init(color: MB.ground.opacity(0.5), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: bandHeight)
        }
        .frame(width: width, height: bandHeight)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
    }
}
