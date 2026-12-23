import SwiftUI
import GameCore

enum LuxuryShelf {
    struct Row: Equatable, Identifiable {
        let indices: [Int]
        let wide: Bool
        var id: Int { indices.first ?? 0 }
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
                BrandPhoto(source: source, size: g.size, icon: .diamond, iconSize: 40)
            }
        }
        .overlay(alignment: .topLeading) { if let tag { LuxuryTag(text: tag).padding(MB.Space.l) } }
        .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.card, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct LuxuryPhotoHeader: View {
    var source: ArtSource?

    static let height: CGFloat = 260

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .overlay {
                GeometryReader { (g: GeometryProxy) in
                    BrandPhoto(source: source, size: g.size, icon: .diamond, iconSize: 40)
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
            .background(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(palette.look.ground.opacity(0.88)))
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

    static let photoHeight: CGFloat = 156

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
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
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
