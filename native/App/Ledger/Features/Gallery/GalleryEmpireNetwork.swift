import SwiftUI

@MainActor enum GalleryEmpireNetwork {
    static let entries: [GalleryEntry] = []

    @ViewBuilder static func sample(_ id: String) -> some View { EmptyView() }
}
