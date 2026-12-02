import SwiftUI

@MainActor enum GalleryEmpireBoard {
    static let entries: [GalleryEntry] = []

    @ViewBuilder static func sample(_ id: String) -> some View { EmptyView() }
}
