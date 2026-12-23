import SwiftUI

struct InboxKindChips: View {
    let kinds: [InboxKind]
    @Binding var selection: InboxKind?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if type.isAccessibilitySize {
            WrapRow(spacing: MB.Space.s) { chips }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) { chips }
                    .padding(.vertical, MB.Space.xs)
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private var chips: some View {
        MBChip(title: "Everything", isSelected: selection == nil) { selection = nil }
            .accessibilityIdentifier("inbox-kind-everything")
        ForEach(kinds) { (k: InboxKind) in
            MBChip(title: k.rawValue, isSelected: selection == k) { selection = k }
                .accessibilityIdentifier("inbox-kind-" + k.rawValue)
        }
    }
}
