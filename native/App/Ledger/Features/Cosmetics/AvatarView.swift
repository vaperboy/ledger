import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

enum AvatarArt {
    /// A layer image from the asset catalogue or the dropped art folder, if the art exists.
    static func image(_ name: String) -> Image? {
        #if canImport(UIKit)
        if let ui = ArtAsset.uiImage(name) { return Image(uiImage: ui) }
        #endif
        return nil
    }

    /// Height of the layer canvas relative to its width.
    static let aspect: CGFloat = 1.1

    /// Outfits still on the older cut, which carries its own neck and shoulders. Every other outfit is cut to the body-base fit
    /// (shoulders 330 wide on row 372 of 563): it sits on the skin-tone body base and may have a `.back` layer (hood, fur, high
    /// collar) drawn behind the head.
    static let unfitted: Set<String> = [
        "camelcoat", "chinos", "cord", "dinnerrose", "ev.alpine.alpinespacoat", "ev.alpine.championsskijacket",
        "ev.alpine.mountaineersparka", "ev.alpine.mountainguideshell", "ev.carnival.harlequinvest", "ev.carnival.sambasequinjacket",
        "ev.garden.gardenpartyshirt", "ev.garden.orangerylinen", "ev.garden.tulipblazer", "ev.harvest.ciderhousewaistcoat",
        "ev.harvest.harvestkingcoat", "ev.harvest.mapleflannel", "ev.harvest.maplegroverobe", "ev.harvest.millersjacket",
        "ev.harvest.pumpkinvelvetsuit", "ev.hearts.candlelightvelvet", "ev.hearts.chocolatierscoat", "ev.hearts.cupidwingjacket",
        "ev.hearts.roseprincecoat", "ev.hearts.roseredblazer", "ev.hearts.sweetheartgalasuit", "ev.heist.dealerswaistcoat",
        "ev.heist.diamondheisttux", "ev.jungle.explorersshirt", "ev.jungle.rainforestlinen", "ev.jungle.templescoutjacket",
        "ev.jungle.tropicalprintsuit", "ev.jungle.vinegreenutilityvest", "ev.lunar.dragondancerobe", "ev.lunar.fortunesilkshirt",
        "ev.lunar.jadebuttontunic", "ev.lunar.teamastersrobe", "ev.neon.lasertux", "ev.newyear.freshstartshirt",
        "ev.newyear.grandfinalecoat", "ev.newyear.midnighttux", "ev.newyear.sparklersuit", "ev.space.nebulasilkshirt",
        "ev.space.orbitbomber", "ev.winter.frostcrowncape", "ev.winter.sleighdriverscoat", "goal.bannercardigan", "goal.coinvest",
        "goal.crestblazer", "goal.crowncollar", "herringbone", "holiday", "labcoat", "linensuit", "manager", "opera", "pilotjk", "racing",
        "rank.executive", "rank.merchant", "rank.trader", "s1.brassbtn", "s1.chairman", "s1.clerkvest", "s1.dayone", "s1.laurelcoat",
        "s1.plus", "s2.greenhousesmock", "s2.harestitch", "s2.mantle", "s2.mint", "s2.orchardgala", "s2.springfinish", "s2.sprout",
        "s2.tulip", "s3.azurelinen", "s3.cannes", "s3.casinotux", "s3.crown", "s3.deckpolo", "s3.dunekaftan", "s3.finisher",
        "s3.sunsetrobe", "s3.sunsetsilk", "s3.terraceshirt", "s3.terracotta", "s3.whitetux", "shirt", "sunlinen", "vest", "whites"
    ]

    static func isFitted(_ id: String) -> Bool { !unfitted.contains(id) }

    /// Rows of the canvas (of 563) over which a face melts into the body base below it.
    static let faceFade: (CGFloat, CGFloat) = (350.0 / 563.0, 374.0 / 563.0)

    /// A hair layer: whether its art file exists, and the picture when it holds real hair. A file that is empty or holds only a stray
    /// fragment gives no picture, so nothing is drawn for it.
    static func hair(_ name: String) -> (exists: Bool, image: Image?) {
        #if canImport(UIKit)
        guard let ui = ArtAsset.uiImage(name) else { return (false, nil) }
        return (true, hasInk(ui, name) ? Image(uiImage: ui) : nil)
        #else
        return (false, nil)
        #endif
    }

    #if canImport(UIKit)
    private static let inked = NSCache<NSString, NSNumber>()

    /// True when at least 2% of the layer is drawn, measured on a 32 x 32 copy and remembered by name.
    private static func hasInk(_ ui: UIImage, _ name: String) -> Bool {
        if let known = inked.object(forKey: name as NSString) { return known.boolValue }
        let side: Int = 32
        var drawn: Int = 0
        if let cg = ui.cgImage,
           let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            if let raw = ctx.data {
                let px: UnsafeMutablePointer<UInt8> = raw.assumingMemoryBound(to: UInt8.self)
                for i in 0..<(side * side) where px[i * 4 + 3] > 40 { drawn += 1 }
            }
        }
        let ok: Bool = drawn >= 20
        inked.setObject(NSNumber(value: ok), forKey: name as NSString)
        return ok
    }
    #endif
}

/// The half-body avatar, drawn in layers: outfit back (fitted outfits), hair behind, body base (fitted outfits), face, outfit,
/// front hair.
/// Each layer uses its art asset when present and a vector placeholder otherwise.
struct HalfBodyAvatar: View {
    var look: AvatarLook
    var width: CGFloat

    var body: some View {
        let outfit: OutfitDef? = AvatarParts.outfit(look.outfit) ?? AvatarParts.outfits.first
        let face: FaceDef? = AvatarParts.face(look.face) ?? AvatarParts.faces.first
        let hairKey: String = AvatarParts.hair(look.hair)?.id ?? "short"
        let tint: Color = AvatarParts.hairColour(look.hairColour)
        let skin: Color = Color(hex: AvatarParts.skin(look.skin)?.colour ?? 0xE0B48E)
        let faceArt: Image? = face.flatMap { (f: FaceDef) -> Image? in AvatarArt.image("avatar.face.\(f.id)") }
        let front: (exists: Bool, image: Image?) = AvatarArt.hair("avatar.hair." + hairKey)
        // A fitted outfit stands on the body base of the face's skin tone; older outfits carry their own neck and shoulders.
        let fitted: Bool = outfit.map { (o: OutfitDef) -> Bool in AvatarArt.isFitted(o.id) } ?? false
        let base: Image? = fitted && faceArt != nil ? face.flatMap { (f: FaceDef) -> Image? in AvatarArt.image("avatar.base." + f.tone) } : nil
        ZStack {
            // a hood or high collar stands behind the head, and hair falls over it
            if fitted, let outfit, let back = AvatarArt.image("avatar.body." + outfit.id + ".back") {
                back.resizable().scaledToFit()
            }
            if let back = AvatarArt.hair("avatar.hair." + hairKey + ".back").image {
                back.resizable().scaledToFit().colorMultiply(tint)
            } else if !front.exists {
                AvatarHairBack(key: hairKey, w: width).foregroundStyle(tint)
            }
            if let base { base.resizable().scaledToFit() }
            // A photo head sits under the outfit so the collar covers its neck; the drawn head sits on top as before.
            if let faceArt {
                if base != nil {
                    // on the body base the face ends at the collarbones, so its photo chest does not smear over the base
                    faceArt.resizable().scaledToFit()
                        .mask(LinearGradient(stops: [.init(color: Color.black, location: 0), .init(color: Color.black, location: AvatarArt.faceFade.0),
                                                     .init(color: Color.clear, location: AvatarArt.faceFade.1)], startPoint: .top, endPoint: .bottom))
                } else {
                    faceArt.resizable().scaledToFit()
                }
            }
            if let outfit {
                plain("avatar.body." + outfit.id) { AvatarBodyArt(outfit: outfit, skin: skin, w: width) }
            }
            if let face, faceArt == nil { AvatarFaceArt(face: face, skin: skin, w: width) }
            if let img = front.image {
                // grey hair art keeps its strands: the colour multiplies over it
                img.resizable().scaledToFit().colorMultiply(tint)
            } else if !front.exists {
                AvatarHairFront(key: hairKey, w: width).foregroundStyle(tint)
            }
        }
        .frame(width: width, height: width * AvatarArt.aspect)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func plain<P: View>(_ name: String, @ViewBuilder placeholder: () -> P) -> some View {
        if let img = AvatarArt.image(name) {
            img.resizable().scaledToFit()
        } else {
            placeholder()
        }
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

    var body: some View {
        // On the layer canvas the eyes sit at 0.40 of its width and the collar at about 0.65; this shows rows 0.14 to 0.76.
        let big: CGFloat = size * 1.6
        HalfBodyAvatar(look: look, width: big)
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
