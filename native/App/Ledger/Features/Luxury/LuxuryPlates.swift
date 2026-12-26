import SwiftUI
import ImageIO
import GameCore

enum LuxuryShelf {
    struct Row: Equatable, Identifiable {
        let indices: [Int]
        let wide: Bool
        var id: Int { indices.first ?? 0 }
    }

    static func tabs(_ categories: [String]) -> [String] {
        let order: [String] = ["watches", "cars", "art", "homes", "yachts", "jets", "estates"]
        return ["all"] + order.filter { categories.contains($0) } + categories.filter { !order.contains($0) }
    }

    static func tabTitle(_ id: String, name: String) -> String {
        let short: [String: String] = ["all": "All", "watches": "Watches", "cars": "Cars", "art": "Art", "homes": "Homes",
                                       "yachts": "Yachts", "jets": "Jets", "estates": "Estates"]
        return short[id] ?? name
    }

    static func rows(count: Int, wides: Bool) -> [Row] {
        var out: [Row] = []
        var next: Int = 1
        var wide = false
        while next < count {
            if wide {
                out.append(Row(indices: [next], wide: true))
                next += 1
            } else {
                out.append(Row(indices: Array(next..<min(next + 2, count)), wide: false))
                next += 2
            }
            if wides { wide.toggle() }
        }
        return out
    }

    static func useLine(use: String, earnsText: String?) -> String {
        let words: String
        switch use {
        case "charter": words = "Chartered out"
        case "rent": words = "Rented out"
        case "museum": words = "On loan to the museum"
        default: words = "Kept for yourself"
        }
        guard let earnsText else { return words }
        return words + " \u{00B7} earns " + earnsText + " a month"
    }
}

enum LuxuryBuyNote {
    static func text(open: Bool, threshold: String, cashText: String, shortBy: String?, refusal: String?) -> String? {
        if !open { return "Buying opens at a net worth of " + threshold + "." }
        if let shortBy { return "Not affordable yet: your cash is " + cashText + ", " + shortBy + " short." }
        return refusal
    }
}

enum LuxuryFit {
    static let reach: CGFloat = 1.5
    static let coverHeight: CGFloat = 460

    static func fills(pixels: CGSize?, box: CGSize, scale: CGFloat) -> Bool {
        guard let pixels, pixels.width > 0, pixels.height > 0 else { return true }
        return max(box.width * scale / pixels.width, box.height * scale / pixels.height) <= reach
    }

    static func spans(pixels: CGSize?, width: CGFloat, scale: CGFloat) -> Bool {
        guard let pixels else { return false }
        return pixels.width * reach / scale >= width
    }

    static func shown(pixels: CGSize?, box: CGSize, scale: CGFloat) -> CGSize {
        guard let pixels, !fills(pixels: pixels, box: box, scale: scale) else { return box }
        let most = CGSize(width: pixels.width * reach / scale, height: pixels.height * reach / scale)
        let share: CGFloat = min(1, box.width / most.width, box.height / most.height)
        return CGSize(width: most.width * share, height: most.height * share)
    }

    @MainActor private static var known: [ArtSource: CGSize] = [:]

    @MainActor static func pixels(_ source: ArtSource?) -> CGSize? {
        guard let source, case .file(let url) = source else { return nil }
        if let hit = known[source] { return hit }
        guard let file = CGImageSourceCreateWithURL(url as CFURL, nil),
              let facts = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
              let w = facts[kCGImagePropertyPixelWidth] as? Int, let h = facts[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let found = CGSize(width: w, height: h)
        known[source] = found
        return found
    }
}

struct LuxuryPhoto: View {
    let source: ArtSource?
    let size: CGSize
    @Environment(\.displayScale) private var scale

    var body: some View {
        let shown: CGSize = LuxuryFit.shown(pixels: LuxuryFit.pixels(source), box: size, scale: scale)
        BrandPhoto(source: source, size: shown, icon: .diamond, iconSize: 40)
            .frame(width: size.width, height: size.height)
    }
}

struct LuxuryPhotoShade: ViewModifier {
    @Environment(\.mbPalette) private var palette
    func body(content: Content) -> some View {
        content
            .padding(.top, MB.Space.xxl)
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                LinearGradient(stops: [
                    .init(color: palette.look.ground.opacity(0), location: 0),
                    .init(color: palette.look.ground.opacity(0.82), location: 0.45),
                    .init(color: palette.look.ground.opacity(0.94), location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
    }
}

struct LuxuryHeroPlate: View {
    @Environment(\.mbPalette) private var palette
    var source: ArtSource?
    var title: String
    var line: String
    var price: String
    var tag: String?
    var height: CGFloat
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.screenTitle)
            Text(line).mbText(.caption)
            Text(price).mbText(.rowFigure, color: accent.color)
        }
        .fixedSize(horizontal: false, vertical: true)
        .modifier(LuxuryPhotoShade())
        .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
        .background {
            GeometryReader { (g: GeometryProxy) in
                LuxuryPhoto(source: source, size: g.size)
            }
        }
        .overlay(alignment: .topLeading) { if let tag { LuxuryTag(text: tag).padding(MB.Space.l) } }
        .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.card, style: .continuous))
        .contentShape(Rectangle())
    }
}

enum LuxuryTitle {
    static func lines(_ title: String) -> Int { max(1, title.split(separator: " ").count) }

    static func call(_ category: String) -> String {
        switch category {
        case "Cars": return "View the car"
        case "Homes": return "View the house"
        case "Yachts": return "View the yacht"
        case "Private jets": return "View the jet"
        case "Estates": return "View the estate"
        default: return "View the piece"
        }
    }
}

struct LuxuryBrandHeading: View {
    var name: String
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(name)
                .font(MBFont.custom(size: 22, weight: 400, figure: false, relativeTo: .title2, type: type, family: .bodoni))
                .foregroundStyle(palette.look.ink)
                .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(accent.color).frame(height: MB.Stroke.hair)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct LuxuryCover: View {
    var source: ArtSource?
    var title: String
    var line: String
    var price: String
    var tag: String?
    var height: CGFloat
    var width: CGFloat
    var top: CGFloat
    @Environment(\.displayScale) private var scale
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var unveiled = false

    private var settled: Bool { unveiled || reduceMotion }

    private var box: CGSize { CGSize(width: width, height: height) }
    private var pixels: CGSize? { LuxuryFit.pixels(source) }
    private var fills: Bool { LuxuryFit.fills(pixels: pixels, box: box, scale: scale) }

    var body: some View {
        Group {
            if fills {
                words
                    .padding(.top, MB.Space.stageFoot * 4)
                    .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
                    .opacity(settled ? 1 : 0)
                    .background { picture }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    whole
                    words.frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, top)
                .opacity(settled ? 1 : 0)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .onAppear {
            guard !unveiled else { return }
            withAnimation(MBMotion.timed(.easeOut, MBMotion.sweep)) { unveiled = true }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let tag { LuxuryTag(text: tag) }
            Text(title)
                .font(MBFont.custom(size: 34, weight: 400, figure: false, relativeTo: .body, type: type, family: .bodoni))
                .foregroundStyle(palette.look.ink)
                .lineLimit(LuxuryTitle.lines(title))
                .minimumScaleFactor(0.5)
            foot
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(MB.Space.xl)
    }

    private var whole: some View {
        let shown: CGSize = LuxuryFit.shown(pixels: pixels, box: box, scale: scale)
        return BrandPhoto(source: source, size: shown, icon: .diamond, iconSize: 40)
            .frame(maxWidth: .infinity)
    }

    private var foot: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.l) {
                figures.mbFixedUnlessLarge()
                Spacer(minLength: MB.Space.s)
                call.mbFixedUnlessLarge()
            }
            VStack(alignment: .leading, spacing: MB.Space.l) {
                figures
                call
            }
        }
    }

    private var figures: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(price).mbText(.heroFigure)
            Text(line).mbText(.caption)
        }
    }

    private var call: some View {
        Text(LuxuryTitle.call(line)).mbText(.body, color: MB.brass)
            .padding(.horizontal, MB.Space.xl)
            .frame(minHeight: MB.Space.touch)
            .overlay { Rectangle().strokeBorder(accent.color, lineWidth: MB.Stroke.hair) }
    }

    private var picture: some View {
        GeometryReader { (g: GeometryProxy) in
            BrandPhoto(source: source, size: g.size, icon: .diamond, iconSize: 40)
                .scaleEffect(settled ? 1 : 1.08)
        }
        .overlay {
            LinearGradient(stops: [
                .init(color: palette.look.ground.opacity(0.62), location: 0),
                .init(color: palette.look.ground.opacity(0), location: 0.3),
                .init(color: palette.look.ground.opacity(0), location: 0.46),
                .init(color: palette.look.ground.opacity(0.78), location: 0.72),
                .init(color: palette.look.ground, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
        }
    }
}

struct LuxuryPhotoHeader: View {
    var source: ArtSource?

    static let height: CGFloat = 320

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .overlay {
                GeometryReader { (g: GeometryProxy) in
                    LuxuryPhoto(source: source, size: g.size)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

struct LuxuryTag: View {
    @Environment(\.mbPalette) private var palette
    var text: String
    @Environment(\.mbAccent) private var accent

    var body: some View {
        Text(text).mbText(.caption, color: accent.color)
            .padding(.horizontal, MB.Space.m)
            .padding(.vertical, MB.Space.snug)
            .background(RoundedRectangle(cornerRadius: palette.look.radii.card, style: .continuous).fill(palette.look.ground.opacity(0.88)))
    }
}

struct LuxuryTile: View {
    var source: ArtSource?
    var title: String
    var price: String
    var lines: [String]
    var tag: String?
    var isNew = false
    @Environment(\.mbAccent) private var accent
    @Environment(\.mbPalette) private var palette

    static let photoHeight: CGFloat = 168

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: Self.photoHeight)
                .overlay {
                    GeometryReader { (g: GeometryProxy) in
                        BrandPhoto(source: source, size: g.size, icon: .diamond)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
                .overlay(alignment: .topLeading) { if let tag { LuxuryTag(text: tag).padding(MB.Space.s) } }
                .overlay(alignment: .topTrailing) { if isNew { MBNewDot().padding(MB.Space.s) } }
                .padding(.bottom, MB.Space.snug)
            Text(title).mbText(.name)
            Text(price).mbText(.rowFigure, color: accent.color)
            ForEach(lines, id: \.self) { (line: String) in
                Text(line).mbText(.caption, color: MB.inkSoft)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
    }
}

struct LuxuryRuled<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            MBHairline()
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LuxuryPieceTitle: View {
    let category: String
    let name: String
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(category).mbText(.overline, color: MB.brass)
            Text(name)
                .font(MBFont.custom(size: 32, weight: 400, figure: false, relativeTo: .largeTitle, type: type, family: .bodoni))
                .foregroundStyle(palette.look.ink)
                .lineLimit(LuxuryTitle.lines(name))
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }
}
