import SwiftUI

struct PeopleHeader: View {
    let title: String
    var subtitle: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(spacing: MB.Space.s) {
                MBAppBack()
                Spacer(minLength: MB.Space.s)
                MBAppTools(place: title)
            }
            Text(title)
                .mbText(.storyTitle)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty {
                Text(subtitle).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.s)
    }
}
