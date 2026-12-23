import SwiftUI

struct InboxOverviewCard: View {
    let overview: InboxOverview

    var body: some View {
        MBFigureGrid(items: items)
            .mbCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("inbox-overview")
    }

    private var items: [MBFigureItem] {
        [MBFigureItem(label: "To answer", value: "\(overview.waiting)", tint: overview.waiting > 0 ? MB.caution : MB.ink),
         MBFigureItem(label: "Unread", value: "\(overview.unread)"),
         MBFigureItem(label: "Next deadline", value: overview.deadline)]
    }
}
