import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

struct PlayerCardShare: Transferable, @unchecked Sendable {
    var data: PlayerCardData

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { (share: PlayerCardShare) -> Data in
            await MainActor.run { PlayerCardFace.png(share.data) }
        }
    }
}

struct PlayerCardShareButton: View {
    var data: PlayerCardData
    var label: String

    var body: some View {
        ShareLink(item: PlayerCardShare(data: data), preview: SharePreview(data.name)) {
            PictureButtonFace(icon: .arrowUpRight)
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier("card-share")
    }
}
