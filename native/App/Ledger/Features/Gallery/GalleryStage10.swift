#if DEBUG
import SwiftUI

extension GalleryCatalog {
    static var stage10: GallerySection {
        GallerySection(id: "stage10", title: "States", entries: [
            GalleryEntry(id: "gallery-10-states", title: "Empty, loading and locked states", note: "Opens this screen.", changesGame: false, run: { s, _ in
                s.push(.galleryStates)
            }),
        ])
    }
}
#endif
