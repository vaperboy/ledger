import SwiftUI

@MainActor enum GalleryEmpire {
    static var section: GallerySection {
        GallerySection(id: "empire", title: "Empire", entries: GalleryEmpireBoard.entries + GalleryEmpireSale.entries + GalleryEmpireNetwork.entries + GalleryEmpireStartups.entries)
    }
}

struct GalleryEmpireStage: View {
    var sampleID: String

    var body: some View {
        content
            .mbScreen(title: sampleID, showsBack: true)
    }

    @ViewBuilder private var content: some View {
        switch String(sampleID.split(separator: "-").first ?? "") {
        case "board": GalleryEmpireBoard.sample(sampleID)
        case "sale": GalleryEmpireSale.sample(sampleID)
        case "network": GalleryEmpireNetwork.sample(sampleID)
        case "startup": GalleryEmpireStartups.sample(sampleID)
        default: MBEmptyState(drawing: .nothingFound, title: "No sample \(sampleID)", action: nil)
        }
    }
}
