import SwiftUI
import UIKit
import Employees

enum MBArtKey: Hashable, Sendable {
    case file(String)
    case cell(sheet: String, cell: String)
    case face(String)
    case avatarHead(lookHash: Int)
    case painting(String)
}

struct MBArt: View {
    let key: MBArtKey
    let contentMode: ContentMode
    let anchor: UnitPoint
    @State private var size: CGSize = .zero

    init(_ key: MBArtKey, contentMode: ContentMode = .fill, anchor: UnitPoint = .center) {
        self.key = key
        self.contentMode = contentMode
        self.anchor = anchor
    }

    var body: some View {
        MBWithinProposal(active: contentMode == .fill, anchor: anchor) { art }
    }

    private var art: some View {
        ArtLoaded(source: source, size: size) { phase in
            if let picture = phase.image {
                picture
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder
            }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
    }

    private var placeholder: some View {
        Rectangle()
            .fill(MB.well)
            .overlay(Rectangle().strokeBorder(MB.hairFaint, lineWidth: 1))
            .overlay {
                if min(size.width, size.height) >= 64 {
                    MBIconView(.crest, size: 22, color: MB.brass.opacity(0.2))
                }
            }
    }

    private var source: ArtSource? { Self.source(key) }

    static func source(_ key: MBArtKey) -> ArtSource? {
        switch key {
        case .file(let name), .painting(let name):
            return ArtAsset.source(name)
        case .cell(let sheet, let cell):
            return ArtLibrary.Sheet(rawValue: sheet).flatMap { ArtLibrary.cellSource($0, cell) }
        case .face(let text):
            return FaceKey(text).map { ArtSource.face($0) }
        case .avatarHead:
            return nil
        }
    }
}

struct MBWithinProposal: Layout {
    var active = true
    var anchor: UnitPoint = .center

    static func clamped(_ wanted: CGSize, to proposal: ProposedViewSize) -> CGSize {
        CGSize(width: proposal.width.map { (limit: CGFloat) -> CGFloat in min(wanted.width, limit) } ?? wanted.width,
               height: proposal.height.map { (limit: CGFloat) -> CGFloat in min(wanted.height, limit) } ?? wanted.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let wanted: CGSize = subviews.first?.sizeThatFits(proposal) ?? .zero
        return active ? Self.clamped(wanted, to: proposal) : wanted
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let point = CGPoint(x: bounds.minX + bounds.width * anchor.x, y: bounds.minY + bounds.height * anchor.y)
        subviews.first?.place(at: point, anchor: anchor, proposal: proposal)
    }
}

struct MBArtCover: View {
    let key: MBArtKey
    var alignment: Alignment = .center

    var body: some View {
        Color.clear
            .overlay(alignment: alignment) { MBArt(key, anchor: alignment == .top ? .top : alignment == .bottom ? .bottom : .center) }
            .clipped()
    }
}
