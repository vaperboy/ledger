import SwiftUI
import Simulation

#if canImport(UIKit)
import UIKit
#endif

enum AvatarArt {
    static let aspect: CGFloat = 1.1
}

struct HalfBodyAvatar: View {
    var look: AvatarLook
    var width: CGFloat
    var mood: OwnerMood = .calm

    #if canImport(UIKit)
    @Environment(\.displayScale) private var scale
    @State private var composed: (key: String, image: UIImage)?

    var body: some View {
        let recipe = CharacterLibrary.recipe(look, mood: mood)
        let pixels: Int = Int((width * scale).rounded())
        let key: String = "character.body|\(String(describing: recipe))|\(pixels)"
        Group {
            if let image = composed.flatMap({ $0.key == key ? $0.image : nil }) ?? ArtLoader.shared.cached(key: key) {
                Image(uiImage: image).resizable().frame(width: width, height: width * AvatarArt.aspect)
            } else {
                Color.clear
            }
        }
        .frame(width: width, height: width * AvatarArt.aspect)
        .accessibilityHidden(true)
        .task(id: key) {
            guard let recipe else { return }
            let displayScale: CGFloat = scale
            let image: UIImage? = await CharacterPictures.render(key: key) {
                CharacterPictures.body(recipe, pixelWidth: pixels, scale: displayScale)
            }
            if let image { withAnimation(MBMotion.fade) { composed = (key, image) } }
        }
    }
    #else
    var body: some View { Color.clear.frame(width: width, height: width * AvatarArt.aspect) }
    #endif
}

struct AvatarHead: View {
    var look: AvatarLook
    var size: CGFloat
    var backdrop: Color = MBAvatarPalette.backdrop
    var mood: OwnerMood = .calm

    #if canImport(UIKit)
    @Environment(\.self) private var env
    @Environment(\.displayScale) private var scale
    @State private var composed: (key: String, image: UIImage)?

    var body: some View {
        let recipe = CharacterLibrary.recipe(look, mood: mood)
        let resolved: Color.Resolved = backdrop.resolve(in: env)
        let pixels: Int = Int((size * scale).rounded())
        let key: String = "character.head|\(String(describing: recipe))|\(pixels)|\(resolved)"
        Group {
            if let image = composed.flatMap({ $0.key == key ? $0.image : nil }) ?? ArtLoader.shared.cached(key: key) {
                Image(uiImage: image).resizable().frame(width: size, height: size)
            } else {
                Circle().fill(backdrop).frame(width: size, height: size)
            }
        }
        .task(id: key) {
            guard let recipe else { return }
            let displayScale: CGFloat = scale
            let image: UIImage? = await CharacterPictures.render(key: key) {
                CharacterPictures.head(recipe, pixels: pixels, scale: displayScale, backdrop: resolved.cgColor)
            }
            if let image { withAnimation(MBMotion.fade) { composed = (key, image) } }
        }
    }
    #else
    var body: some View { Circle().fill(backdrop).frame(width: size, height: size) }
    #endif
}
