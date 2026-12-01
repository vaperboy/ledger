import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

enum AvatarArt {
    /// Height of the layer canvas relative to its width.
    static let aspect: CGFloat = 1.1

    /// Rows of the canvas (of 563) over which a face melts into the body base below it.
    static let faceFade: (CGFloat, CGFloat) = (350.0 / 563.0, 390.0 / 563.0)
}

/// The half-body avatar: one cached picture per look, composed off the main thread; looks with missing art draw in layers.
struct HalfBodyAvatar: View {
    var look: AvatarLook
    var width: CGFloat

    #if canImport(UIKit)
    @Environment(\.self) private var env
    @Environment(\.displayScale) private var scale
    @State private var composed: (key: String, image: UIImage)?

    var body: some View {
        let plan: AvatarPlan? = AvatarPlan.make(look, in: env)
        let pixels: Int = Int((width * scale).rounded())
        let key: String = "avatar.body|\(plan.hashValue)|\(pixels)"
        Group {
            if let plan {
                if let image = composed.flatMap({ $0.key == key ? $0.image : nil }) ?? ArtLoader.shared.cached(key: key) {
                    Image(uiImage: image).resizable().frame(width: width, height: width * AvatarArt.aspect)
                } else {
                    Color.clear
                }
            } else {
                LayeredHalfBodyAvatar(look: look, width: width)
            }
        }
        .frame(width: width, height: width * AvatarArt.aspect)
        .accessibilityHidden(true)
        .task(id: key) {
            guard let plan else { return }
            if ArtLoader.shared.cached(key: key) != nil { return }
            let displayScale: CGFloat = scale
            let image: UIImage? = await ArtLoader.shared.render(key: key) {
                AvatarComposer.body(plan, pixelWidth: pixels).map { UIImage(cgImage: $0, scale: displayScale, orientation: .up) }
            }
            if let image { withAnimation(ArtLoader.fade) { composed = (key, image) } }
        }
    }
    #else
    var body: some View {
        LayeredHalfBodyAvatar(look: look, width: width)
    }
    #endif
}

private struct AvatarLayer: View {
    var name: String
    var width: CGFloat
    var tint: Color?

    var body: some View {
        ArtLoaded(source: ArtAsset.source(name), size: CGSize(width: width, height: width * AvatarArt.aspect)) { phase in
            if let image = phase.image {
                if let tint {
                    image.resizable().scaledToFit().colorMultiply(tint)
                } else {
                    image.resizable().scaledToFit()
                }
            } else {
                Color.clear
            }
        }
    }
}

/// The half-body avatar drawn in layers: outfit back (fitted outfits), hair behind, body base (fitted outfits), face, outfit, front hair.
/// Each layer uses its art asset when present and a vector placeholder otherwise.
struct LayeredHalfBodyAvatar: View {
    var look: AvatarLook
    var width: CGFloat

    var body: some View {
        let outfit: OutfitDef? = AvatarParts.outfit(look.outfit) ?? AvatarParts.outfits.first
        let face: FaceDef? = AvatarParts.face(look.face) ?? AvatarParts.faces.first
        let hairKey: String = AvatarParts.hair(look.hair)?.id ?? "short"
        let tint: Color = AvatarParts.hairColour(look.hairColour)
        let skin: Color = Color(hex: AvatarParts.skin(look.skin)?.colour ?? 0xE0B48E)
        let faceName: String? = face.map { "avatar.face.\($0.id)" }
        let hasFace: Bool = faceName.map { ArtAsset.exists($0) } ?? false
        let bodyName: String? = outfit.map { "avatar.body." + $0.id }
        let fitted: Bool = bodyName.map { ArtAsset.exists($0) } ?? false
        let baseName: String? = fitted && hasFace ? face.map { "avatar.base." + $0.tone + ($0.variant >= 2 ? ".f" : ".m") } : nil
        let hasBase: Bool = baseName.map { ArtAsset.exists($0) } ?? false
        let frontName: String = "avatar.hair." + hairKey
        let backName: String = frontName + ".back"
        let frontExists: Bool = ArtAsset.exists(frontName)
        ZStack {
            if fitted, let bodyName, ArtAsset.exists(bodyName + ".back") {
                AvatarLayer(name: bodyName + ".back", width: width, tint: nil)
            }
            if ArtAsset.exists(backName) {
                AvatarLayer(name: backName, width: width, tint: tint)
            } else if !frontExists {
                AvatarHairBack(key: hairKey, w: width).foregroundStyle(tint)
            }
            if hasBase, let baseName { AvatarLayer(name: baseName, width: width, tint: nil) }
            if hasFace, let faceName {
                if hasBase {
                    AvatarLayer(name: faceName, width: width, tint: nil)
                        .mask(LinearGradient(stops: [.init(color: Color.black, location: 0), .init(color: Color.black, location: AvatarArt.faceFade.0),
                                                     .init(color: Color.clear, location: AvatarArt.faceFade.1)], startPoint: .top, endPoint: .bottom))
                } else {
                    AvatarLayer(name: faceName, width: width, tint: nil)
                }
            }
            if let outfit, let bodyName {
                if fitted {
                    AvatarLayer(name: bodyName, width: width, tint: nil)
                } else {
                    AvatarBodyArt(outfit: outfit, skin: skin, w: width)
                }
            }
            if let face, !hasFace { AvatarFaceArt(face: face, skin: skin, w: width) }
            if frontExists {
                AvatarLayer(name: frontName, width: width, tint: tint)
            } else {
                AvatarHairFront(key: hairKey, w: width).foregroundStyle(tint)
            }
        }
        .frame(width: width, height: width * AvatarArt.aspect)
        .accessibilityHidden(true)
    }
}

/// The half-body avatar as a portrait window: it stands behind a ledge line that spans the width it is given, and the last of the torso
/// fades into the line, so the cut reads as the edge of a frame.
struct AvatarPortrait: View {
    var look: AvatarLook
    var width: CGFloat
    /// Height of the window above the ledge; the avatar is aligned to its bottom.
    var height: CGFloat

    var body: some View {
        let solid: CGFloat = max(0, 1 - 12 / max(height, 1))
        VStack(spacing: 0) {
            HalfBodyAvatar(look: look, width: width)
                .frame(width: width, height: height, alignment: .bottom)
                .clipped()
                .mask(LinearGradient(stops: [.init(color: Color.black, location: 0), .init(color: Color.black, location: solid),
                                             .init(color: Color.black.opacity(0.3), location: 1)], startPoint: .top, endPoint: .bottom))
            Rectangle().fill(Color.white.opacity(0.55)).frame(height: 1.5)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The one small round avatar, for every list, row, picker cell and button: the face centred, the eyes at about 42% of the height, and the
/// crop reaching down past the chin to the collar, on a colour disc.
struct AvatarHead: View {
    var look: AvatarLook
    var size: CGFloat
    var backdrop: Color = Color(hex: 0x2A2C30)

    #if canImport(UIKit)
    @Environment(\.self) private var env
    @Environment(\.displayScale) private var scale
    @State private var composed: (key: String, image: UIImage)?

    var body: some View {
        let plan: AvatarPlan? = AvatarPlan.make(look, in: env)
        let resolved: Color.Resolved = backdrop.resolve(in: env)
        let pixels: Int = Int((size * scale).rounded())
        let key: String = "avatar.head|\(plan.hashValue)|\(pixels)|\(resolved)"
        Group {
            if plan != nil {
                if let image = composed.flatMap({ $0.key == key ? $0.image : nil }) ?? ArtLoader.shared.cached(key: key) {
                    Image(uiImage: image).resizable().frame(width: size, height: size)
                } else {
                    Circle().fill(backdrop).frame(width: size, height: size)
                }
            } else {
                layered
            }
        }
        .task(id: key) {
            guard let plan else { return }
            if ArtLoader.shared.cached(key: key) != nil { return }
            let displayScale: CGFloat = scale
            let pointSize: CGFloat = size
            let image: UIImage? = await ArtLoader.shared.render(key: key) {
                AvatarComposer.head(plan, pointSize: pointSize, scale: displayScale, backdrop: resolved)
                    .map { UIImage(cgImage: $0, scale: displayScale, orientation: .up) }
            }
            if let image { withAnimation(ArtLoader.fade) { composed = (key, image) } }
        }
    }
    #else
    var body: some View { layered }
    #endif

    private var layered: some View {
        // On the layer canvas the eyes sit at 0.40 of its width and the collar at about 0.65; this shows rows 0.14 to 0.76.
        let big: CGFloat = size * 1.6
        return LayeredHalfBodyAvatar(look: look, width: big)
            .offset(y: -size * 0.22)
            .frame(width: size, height: size, alignment: .top)
            .background(backdrop)
            .clipShape(Circle())
    }
}

private struct VShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct AvatarFaceArt: View {
    var face: FaceDef
    var skin: Color
    var w: CGFloat

    var body: some View {
        let sharp: Bool = face.variant % 2 == 1
        let ink: Color = Color(hex: 0x1E1B1A)
        ZStack {
            Circle().fill(skin).frame(width: w * 0.06, height: w * 0.06).position(x: w * 0.315, y: w * 0.385)
            Circle().fill(skin).frame(width: w * 0.06, height: w * 0.06).position(x: w * 0.685, y: w * 0.385)
            Ellipse().fill(skin).frame(width: w * 0.36, height: w * 0.42).position(x: w * 0.5, y: w * 0.36)
            Ellipse().fill(ink).frame(width: w * (sharp ? 0.04 : 0.032), height: w * (sharp ? 0.026 : 0.04)).position(x: w * 0.425, y: w * 0.37)
            Ellipse().fill(ink).frame(width: w * (sharp ? 0.04 : 0.032), height: w * (sharp ? 0.026 : 0.04)).position(x: w * 0.575, y: w * 0.37)
            Capsule().fill(ink.opacity(0.7)).frame(width: w * 0.07, height: w * 0.012)
                .rotationEffect(.degrees(sharp ? 8 : -3)).position(x: w * 0.425, y: w * 0.335)
            Capsule().fill(ink.opacity(0.7)).frame(width: w * 0.07, height: w * 0.012)
                .rotationEffect(.degrees(sharp ? -8 : 3)).position(x: w * 0.575, y: w * 0.335)
            Capsule().fill(Color.black.opacity(0.13)).frame(width: w * 0.022, height: w * 0.05).position(x: w * 0.5, y: w * 0.425)
            Capsule().fill(Color(hex: 0x8A4A44)).frame(width: w * (sharp ? 0.07 : 0.09), height: w * 0.018)
                .rotationEffect(.degrees(sharp ? -6 : 0)).position(x: w * 0.5, y: w * 0.495)
        }
        .frame(width: w, height: w * AvatarArt.aspect)
    }
}

private struct AvatarBodyArt: View {
    var outfit: OutfitDef
    var skin: Color
    var w: CGFloat

    var body: some View {
        let main: Color = Color(hex: outfit.main)
        let trim: Color = Color(hex: outfit.trim)
        ZStack {
            Rectangle().fill(skin).frame(width: w * 0.12, height: w * 0.14).position(x: w * 0.5, y: w * 0.58)
            UnevenRoundedRectangle(topLeadingRadius: w * 0.26, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: w * 0.26)
                .fill(outfit.id == "vest" ? trim : main)
                .frame(width: w * 0.92, height: w * 0.48).position(x: w * 0.5, y: w * 0.86)
            details(main: main, trim: trim)
        }
        .frame(width: w, height: w * AvatarArt.aspect)
    }

    @ViewBuilder private func details(main: Color, trim: Color) -> some View {
        switch outfit.id {
        case "shirt":
            VShape().fill(skin).frame(width: w * 0.2, height: w * 0.1).position(x: w * 0.5, y: w * 0.665)
            VShape().stroke(trim, lineWidth: w * 0.012).frame(width: w * 0.24, height: w * 0.12).position(x: w * 0.5, y: w * 0.675)
        case "polo":
            VShape().fill(skin).frame(width: w * 0.18, height: w * 0.08).position(x: w * 0.5, y: w * 0.655)
            Capsule().fill(trim).frame(width: w * 0.22, height: w * 0.03).position(x: w * 0.5, y: w * 0.63)
            Circle().fill(trim).frame(width: w * 0.02, height: w * 0.02).position(x: w * 0.5, y: w * 0.72)
            Circle().fill(trim).frame(width: w * 0.02, height: w * 0.02).position(x: w * 0.5, y: w * 0.77)
        case "hoodie":
            Ellipse().stroke(trim, lineWidth: w * 0.05).frame(width: w * 0.3, height: w * 0.12).position(x: w * 0.5, y: w * 0.635)
            Capsule().fill(trim).frame(width: w * 0.012, height: w * 0.12).position(x: w * 0.46, y: w * 0.74)
            Capsule().fill(trim).frame(width: w * 0.012, height: w * 0.12).position(x: w * 0.54, y: w * 0.74)
        case "blazer":
            VShape().fill(trim).frame(width: w * 0.22, height: w * 0.2).position(x: w * 0.5, y: w * 0.72)
            VShape().fill(main.opacity(0.7)).frame(width: w * 0.1, height: w * 0.24).rotationEffect(.degrees(24)).position(x: w * 0.4, y: w * 0.74)
            VShape().fill(main.opacity(0.7)).frame(width: w * 0.1, height: w * 0.24).rotationEffect(.degrees(-24)).position(x: w * 0.6, y: w * 0.74)
        case "suit":
            VShape().fill(Color(hex: 0xF1EBDD)).frame(width: w * 0.22, height: w * 0.2).position(x: w * 0.5, y: w * 0.72)
            Capsule().fill(trim).frame(width: w * 0.045, height: w * 0.17).position(x: w * 0.5, y: w * 0.76)
            Circle().fill(trim).frame(width: w * 0.05, height: w * 0.05).position(x: w * 0.5, y: w * 0.665)
        case "turtleneck":
            Capsule().fill(trim).frame(width: w * 0.2, height: w * 0.1).position(x: w * 0.5, y: w * 0.62)
        case "vest":
            VShape().fill(skin).frame(width: w * 0.2, height: w * 0.09).position(x: w * 0.5, y: w * 0.66)
            RoundedRectangle(cornerRadius: w * 0.04).fill(main).frame(width: w * 0.5, height: w * 0.42).position(x: w * 0.5, y: w * 0.89)
            VShape().fill(trim).frame(width: w * 0.16, height: w * 0.16).position(x: w * 0.5, y: w * 0.7)
        default:
            VShape().fill(Color(hex: 0xF1EBDD)).frame(width: w * 0.18, height: w * 0.2).position(x: w * 0.5, y: w * 0.72)
            Capsule().fill(trim).frame(width: w * 0.12, height: w * 0.035).position(x: w * 0.5, y: w * 0.655)
        }
    }
}

private struct AvatarHairBack: View {
    var key: String
    var w: CGFloat

    var body: some View {
        ZStack {
            switch key {
            case "buzz":
                Ellipse().frame(width: w * 0.38, height: w * 0.36).position(x: w * 0.5, y: w * 0.31)
            case "long":
                RoundedRectangle(cornerRadius: w * 0.18).frame(width: w * 0.5, height: w * 0.64).position(x: w * 0.5, y: w * 0.5)
            case "bun":
                Ellipse().frame(width: w * 0.42, height: w * 0.4).position(x: w * 0.5, y: w * 0.3)
                Circle().frame(width: w * 0.15, height: w * 0.15).position(x: w * 0.5, y: w * 0.115)
            case "curly":
                ForEach(0..<7, id: \.self) { (i: Int) in
                    let a: Double = Double.pi * Double(i) / 6
                    Circle().frame(width: w * 0.15, height: w * 0.15)
                        .position(x: w * (0.5 - 0.21 * CGFloat(cos(a))), y: w * (0.33 - 0.2 * CGFloat(sin(a))))
                }
                Ellipse().frame(width: w * 0.4, height: w * 0.36).position(x: w * 0.5, y: w * 0.32)
            case "tail":
                Ellipse().frame(width: w * 0.42, height: w * 0.4).position(x: w * 0.5, y: w * 0.3)
                Capsule().frame(width: w * 0.09, height: w * 0.28).rotationEffect(.degrees(-18)).position(x: w * 0.74, y: w * 0.44)
            case "bald":
                EmptyView()
            default:
                Ellipse().frame(width: w * 0.42, height: w * 0.4).position(x: w * 0.5, y: w * 0.3)
            }
        }
        .frame(width: w, height: w * AvatarArt.aspect)
    }
}

private struct AvatarHairFront: View {
    var key: String
    var w: CGFloat

    var body: some View {
        ZStack {
            switch key {
            case "bald":
                EmptyView()
            case "buzz":
                Ellipse().frame(width: w * 0.34, height: w * 0.06).position(x: w * 0.5, y: w * 0.185)
            case "side":
                Ellipse().frame(width: w * 0.4, height: w * 0.1).rotationEffect(.degrees(-10)).position(x: w * 0.47, y: w * 0.2)
            case "curly":
                ForEach(0..<3, id: \.self) { (i: Int) in
                    Circle().frame(width: w * 0.1, height: w * 0.1).position(x: w * (0.44 + 0.06 * CGFloat(i)), y: w * 0.19)
                }
            default:
                Ellipse().frame(width: w * 0.37, height: w * 0.11).position(x: w * 0.5, y: w * 0.205)
            }
        }
        .frame(width: w, height: w * AvatarArt.aspect)
    }
}
