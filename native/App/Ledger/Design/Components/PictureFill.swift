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

    @ViewBuilder private func picture(_ size: CGSize) -> some View {
        if still {
            if let source, let image = ArtTone.picture(source) {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFill().frame(width: size.width, height: size.height, alignment: crop)
            } else {
                Color.clear
            }
        } else {
            ArtLoaded(source: source, size: CGSize(width: max(430, size.width), height: max(430, size.height))) { (phase: ArtPhase) in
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
