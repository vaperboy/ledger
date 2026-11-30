import SwiftUI
import UIKit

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
        Group {
            if let picture = resolve() {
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

    private func resolve() -> Image? {
        switch key {
        case .file(let name), .painting(let name):
            return ArtLibrary.droppedImage(name).map { Image(uiImage: $0) }
        case .cell(let sheet, let cell):
            return ArtLibrary.Sheet(rawValue: sheet).flatMap { ArtLibrary.image($0, cell) }.map { Image(uiImage: $0) }
        case .face(let text):
            return FaceSheet.image(text).map { Image(decorative: $0, scale: 1) }
        case .avatarHead:
            return nil
        }
    }
}
