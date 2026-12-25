import SwiftUI

struct InboxOverviewLine: View {
    let headline: String
    let line: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(headline).mbText(.pageTitle)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("inbox-headline")
            if !line.isEmpty {
                Text(line).mbText(.body, color: MB.inkSoft)
                    .accessibilityIdentifier("inbox-overview")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
