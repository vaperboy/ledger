import SwiftUI

struct PictureFill: View {
    var source: ArtSource?
    var still: Bool = false
    var crop: Alignment = .center

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            picture(g.size)
                .frame(width: g.size.width, height: g.size.height, alignment: crop)
                .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func decodeSize(_ shown: CGSize) -> CGSize {
        let longest: CGFloat = max(shown.width, shown.height)
        let side: CGFloat = longest > 0 ? max(longest, min(430, longest * 2)) : 430
        return CGSize(width: side, height: side)
    }

    static let tallAspect: CGFloat = 2796.0 / 1290.0

    static func tallDecodeSize(_ shown: CGSize) -> CGSize {
        let side: CGFloat = max(shown.height, shown.width * tallAspect)
        return CGSize(width: side, height: side)
    }

    @ViewBuilder private func picture(_ size: CGSize) -> some View {
        if still {
            if let source, let image = ArtTone.picture(source) {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFill().frame(width: size.width, height: size.height, alignment: crop)
            } else {
                Color.clear
            }
        } else {
            ArtLoaded(source: source, size: Self.decodeSize(size)) { (phase: ArtPhase) in
                if let image = phase.image {
                    image.resizable().interpolation(.high).scaledToFill().frame(width: size.width, height: size.height, alignment: crop)
                } else {
                    Color.clear
                }
            }
        }
    }
}

struct PictureContain: View {
    var source: ArtSource?
    var side: CGFloat
    var still: Bool = false

    var body: some View {
        Group {
            if still {
                if let source, let image = ArtTone.picture(source) {
                    Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
                }
            } else {
                ArtLoaded(source: source, size: CGSize(width: side, height: side)) { (phase: ArtPhase) in
                    if let image = phase.image { image.resizable().interpolation(.high).scaledToFit() } else { Color.clear }
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

struct ReadyPicture: View {
    var source: ArtSource?
    var side: CGFloat
    @Environment(\.displayScale) private var scale

    static func pixels(side: CGFloat, scale: CGFloat) -> Int {
        ArtLoader.bucket(points: CGSize(width: side, height: side), scale: scale)
    }

    var body: some View {
        Group {
            if let source, let image = ArtLoader.shared.ready(source, pixels: Self.pixels(side: side, scale: scale), scale: scale) {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

struct PictureButton: View {
    var icon: MBIcon
    var label: String
    var action: () -> Void

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            PictureButtonFace(icon: icon)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label)
    }
}

struct PictureButtonFace: View {
    var icon: MBIcon

    var body: some View {
        MBIconView(icon, size: 20, color: Color(hex: LookContrast.white))
            .frame(width: 46, height: 46)
            .background(Circle().fill(Color(hex: LookContrast.ground, opacity: 0.66)))
            .contentShape(Circle())
    }
}
