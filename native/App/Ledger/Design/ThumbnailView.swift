import SwiftUI
import Employees

enum ThumbKind: String, CaseIterable {
    case premises
    case person
    case trade
    case luxury
    case premisesPhoto
    case logo
    case trophy

    var fallbackGlyph: String {
        switch self {
        case .premises: return Glyph.home
        case .person: return Glyph.person
        case .trade: return Glyph.group
        case .luxury: return Glyph.luxury
        case .premisesPhoto: return Glyph.home
        case .logo: return Glyph.group
        case .trophy: return Glyph.achievements
        }
    }
}

enum ThumbShape {
    case round
    case square
    case wide
}

struct ThumbSpec {
    var kind: ThumbKind
    var key: String
    var glyph: String? = nil
    var initials: String? = nil
    var shape: ThumbShape = .round
    var face: String? = nil
}

struct ThumbnailView: View {
    var kind: ThumbKind
    var key: String
    var size: CGFloat = 40
    var shape: ThumbShape = .round
    var glyph: String? = nil
    var initials: String? = nil
    var tint: Color = Theme.gold
    var face: String? = nil

    init(kind: ThumbKind, key: String, size: CGFloat = 40, shape: ThumbShape = .round, glyph: String? = nil, initials: String? = nil, tint: Color = Theme.gold,
         face: String? = nil) {
        self.kind = kind; self.key = key; self.size = size; self.shape = shape
        self.glyph = glyph; self.initials = initials; self.tint = tint
        self.face = face
    }

    init(_ spec: ThumbSpec, size: CGFloat = 40, tint: Color = Theme.gold) {
        self.init(kind: spec.kind, key: spec.key, size: size, shape: spec.shape, glyph: spec.glyph, initials: spec.initials, tint: tint, face: spec.face)
    }

    private var corner: CGFloat { max(6, size * 0.22) }

    private var slotWidth: CGFloat { shape == .wide ? (size * 16 / 9).rounded() : size }

    var body: some View {
        slot.frame(width: slotWidth, height: size).accessibilityHidden(true)
    }

    private var source: ArtSource? {
        switch kind {
        case .premises, .trade: return nil
        case .person: return FaceKey(face).map { ArtSource.face($0) }
        case .luxury: return ArtLibrary.luxurySource(itemID: key)
        case .premisesPhoto:
            return key.hasPrefix("items:") ? ArtLibrary.cellSource(.items, String(key.dropFirst(6))) : ArtLibrary.premisesSource(key)
        case .logo: return ArtLibrary.logoSource(key)
        case .trophy: return ArtLibrary.trophySource(key)
        }
    }

    private var slot: some View {
        ArtLoaded(source: source, size: CGSize(width: slotWidth, height: size)) { phase in
            switch phase {
            case .image(let img): pictureView(img)
            case .loading: ArtPlaceholder(shape: shape == .round || kind == .person ? .round : .rounded(0.22)).frame(width: slotWidth, height: size)
            case .missing: placeholder
            }
        }
    }

    @ViewBuilder private func pictureView(_ img: Image) -> some View {
        let image = img.resizable().interpolation(.high).scaledToFill().frame(width: slotWidth, height: size).clipped()
        if shape == .round || kind == .person {
            image.clipShape(Circle()).overlay(Circle().strokeBorder(Theme.borderStrong, lineWidth: 1))
        } else {
            let box = RoundedRectangle(cornerRadius: corner, style: .continuous)
            image.clipShape(box).overlay(box.strokeBorder(Theme.borderStrong, lineWidth: 1))
        }
    }

    @ViewBuilder private var placeholder: some View {
        if kind == .trade && EmblemCatalog.hasTrade(key) {
            ItemArt(trade: key, size: size, shape: shape == .round ? .round : .tile)
        } else if shape == .round {
            if kind == .person || kind == .logo, let initials, !initials.isEmpty {
                TeamInitials(name: initials, size: size)
            } else {
                IconCircle(glyph: glyph ?? kind.fallbackGlyph, size: size, tint: tint)
            }
        } else {
            let box = RoundedRectangle(cornerRadius: corner, style: .continuous)
            squareFallback
                .frame(width: slotWidth, height: size)
                .overlay(box.strokeBorder(Theme.borderStrong, lineWidth: 1))
        }
    }

    @ViewBuilder private var squareFallback: some View {
        if kind == .logo, let initials, !initials.isEmpty {
            Text(ArtLibrary.initials(initials)).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(tint)
        } else {
            GlyphView(glyph: glyph ?? kind.fallbackGlyph, size: size * 0.5, weight: 1.5, tint: tint)
        }
    }
}
