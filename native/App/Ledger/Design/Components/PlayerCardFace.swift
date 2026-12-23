import SwiftUI
import Simulation

struct PlayerBackdrop: View {
    var worn: [String: String]
    var still: Bool = false
    var crop: Alignment = .center

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x2A3556), Color(hex: LookContrast.ground)], startPoint: .top, endPoint: .bottom)
            picture
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var picture: some View {
        switch FounderBackdrop(worn: worn) {
        case .picture(let reward)?:
            if still {
                ZStack {
                    BackdropFallback(reward: reward)
                    PictureFill(source: CosmeticArt.source(reward), still: true, crop: crop)
                }
            } else {
                BackdropPicture(reward: reward, crop: crop)
            }
        case .card(let def)?:
            CardFace(def: def, radius: 0, live: !still)
        case nil:
            EmptyView()
        }
    }
}

struct PlayerFigureArt: View {
    var look: AvatarLook
    var width: CGFloat
    var still: Bool = false
    @Environment(\.self) private var env

    var body: some View {
        Group {
            if still, let image = composed {
                Image(uiImage: image).resizable().interpolation(.high)
            } else {
                HalfBodyAvatar(look: look, width: width)
            }
        }
        .frame(width: width, height: width * AvatarArt.aspect)
        .accessibilityHidden(true)
    }

    private var composed: UIImage? {
        guard let plan = AvatarPlan.make(look, in: env) else { return nil }
        return AvatarComposer.body(plan, pixelWidth: Int(width * 3)).map { UIImage(cgImage: $0) }
    }
}

struct PlayerEmblem: View {
    var worn: [String: String]
    var size: CGFloat
    var still: Bool = false

    var body: some View {
        if let reward = LookKit.item(worn[SeasonReward.Kind.richListFlair.rawValue] ?? "") {
            if still {
                if let source = CosmeticArt.source(reward) {
                    PictureContain(source: source, side: size, still: true)
                } else {
                    FlairFallback(reward: reward, size: size)
                }
            } else {
                FlairMark(reward: reward, size: size, glows: false).accessibilityIdentifier("card-flair")
            }
        }
    }
}

struct NamePlateFace: View {
    var name: String
    var worn: [String: String]
    var width: CGFloat

    private var height: CGFloat { width * 0.42 }
    private var reward: SeasonReward? { LookKit.item(worn[SeasonReward.Kind.namePlate.rawValue] ?? "") }

    var body: some View {
        plate
            .frame(width: width, height: height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
    }

    @ViewBuilder private var plate: some View {
        if let reward, let source = CosmeticArt.source(reward), let reading = ArtTone.reading(source), let image = ArtTone.cropped(source) {
            picturePlate(image, reading: reading)
        } else if let reward {
            drawnPlate(top: EmblemCatalog.mix(LookKit.deep(reward), LookKit.tint(reward), 0.22), bottom: LookKit.deep(reward), rim: LookKit.tint(reward))
        } else {
            drawnPlate(top: 0x232B42, bottom: 0x121829, rim: 0xD6B889)
        }
    }

    private func size(of image: UIImage) -> CGSize {
        let natural: CGFloat = image.size.height > 0 ? image.size.width / image.size.height : 2
        let ratio: CGFloat = min(max(natural, 2.5), natural * 1.35)
        let w: CGFloat = min(width, height * ratio)
        return CGSize(width: w, height: w / ratio)
    }

    private func picturePlate(_ image: UIImage, reading: ArtTone.Reading) -> some View {
        let box: CGSize = size(of: image)
        let ink: LookContrast.PlateInk = LookContrast.plateInk(low: reading.low, high: reading.high)
        return ZStack {
            Image(uiImage: image).resizable().interpolation(.high).frame(width: box.width, height: box.height)
            words(box.width, ink: ink)
        }
    }

    private func drawnPlate(top: UInt32, bottom: UInt32, rim: UInt32) -> some View {
        let w: CGFloat = width * 0.94
        let ink: LookContrast.PlateInk = LookContrast.plateInk(low: min(LookContrast.luminance(top), LookContrast.luminance(bottom)),
                                                               high: max(LookContrast.luminance(top), LookContrast.luminance(bottom)))
        let shape = RoundedRectangle(cornerRadius: w * 0.07, style: .continuous)
        return ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(Color(hex: rim), lineWidth: 2))
                .frame(width: w, height: w * 0.34)
            words(w, ink: ink)
        }
    }

    private func words(_ plate: CGFloat, ink: LookContrast.PlateInk) -> some View {
        let color: Color = Color(hex: ink.dark ? LookContrast.darkInk : LookContrast.white)
        let veil: Color = Color(hex: ink.dark ? LookContrast.white : 0x000000, opacity: ink.scrim)
        return FittedName(name: name, width: plate * 0.74, base: plate * 0.115, floor: plate * 0.075, color: color)
            .frame(maxWidth: plate * 0.74)
            .padding(.horizontal, plate * 0.03)
            .padding(.vertical, plate * 0.012)
            .background(Capsule().fill(veil))
    }
}

struct PlayerCardFace: View {
    var data: PlayerCardData
    var width: CGFloat
    var still: Bool = false

    private var height: CGFloat { width * 1.36 }
    private var ink: Color { Color(hex: LookContrast.white) }
    static func line(_ data: PlayerCardData) -> String {
        [data.levelText, data.title].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.09, style: .continuous)
        ZStack(alignment: .top) {
            PlayerBackdrop(worn: data.worn, still: still)
            shade(from: 0.54, solid: 0.82)
            PlayerFigureArt(look: data.avatar, width: width * 0.816, still: still)
                .frame(width: width, height: height * 0.73, alignment: .bottom)
            shade(from: 0.64, solid: 0.84)
            emblem
            words
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color(hex: 0xFFE2A0, opacity: 0.75), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Player card, " + data.name + ", " + Self.line(data))
    }

    private func shade(from start: Double, solid: Double) -> some View {
        LinearGradient(stops: [.init(color: .clear, location: start), .init(color: Color(hex: LookContrast.ground, opacity: 0.9), location: solid),
                               .init(color: Color(hex: LookContrast.ground, opacity: 0.94), location: 1)], startPoint: .top, endPoint: .bottom)
    }

    private var emblem: some View {
        PlayerEmblem(worn: data.worn, size: width * 0.17, still: still)
            .padding(width * 0.05)
            .frame(width: width, alignment: .topTrailing)
    }

    private var words: some View {
        VStack(spacing: width * 0.012) {
            NamePlateFace(name: data.name, worn: data.worn, width: width * 0.7)
            Text(Self.line(data))
                .font(MBFont.fixed(size: max(12, width * 0.05), weight: 500))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, width * 0.04)
        }
        .padding(.bottom, height * 0.035)
        .frame(width: width, height: height, alignment: .bottom)
    }

    @MainActor static func png(_ data: PlayerCardData) -> Data {
        let page = PlayerCardFace(data: data, width: 340, still: true)
            .padding(12)
            .background(Color(hex: LookContrast.ground))
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        return renderer.uiImage?.pngData() ?? Data()
    }
}
