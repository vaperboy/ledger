import SwiftUI

struct MBFounderCard: View {
    typealias Summary = PlayerCardData

    enum Stage { case blank, filling, signed, stamped, live }

    var summary: Summary
    var stage: Stage = .live

    var body: some View {
        PlayerCard(data: summary)
    }
}
