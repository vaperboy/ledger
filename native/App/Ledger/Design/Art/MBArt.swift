import SwiftUI
import UIKit
import Employees

/// The art a screen can ask for; the cases are final, how they load may change.
enum MBArtKey: Hashable, Sendable {
    case file(String)
    case cell(sheet: String, cell: String)
    case face(String)
    case avatarHead(lookHash: Int)
    case painting(String)
}

/// The one view that shows game art; the loader behind it may change, its initialiser does not.
struct MBArt: View {
    let key: MBArtKey
    let contentMode: ContentMode
    @State private var size: CGSize = .zero

    init(_ key: MBArtKey, contentMode: ContentMode = .fill) {
        self.key = key
        self.contentMode = contentMode
    }

    var body: some View {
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
        .accessibilityHidden(true)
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

    private var source: ArtSource? {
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
