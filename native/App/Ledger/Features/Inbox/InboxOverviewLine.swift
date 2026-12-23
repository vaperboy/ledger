import SwiftUI

struct InboxOverviewLine: View {
    let overview: InboxOverview

    private var text: String {
        "\(overview.waiting) to answer, \(overview.unread) unread, next deadline: \(overview.deadline)"
    }

    var body: some View {
        Text(text)
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("inbox-overview")
    }
}
