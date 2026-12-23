import SwiftUI

struct InboxKindChips: View {
    let kinds: [InboxKind]
    @Binding var selection: InboxKind?

    var body: some View {
        InboxChipStrip(label: "Kind") {
            InboxChip(title: "Everything", isOn: selection == nil, identifier: "inbox-kind-everything") { selection = nil }
            ForEach(kinds) { (k: InboxKind) in
                InboxChip(title: k.rawValue, isOn: selection == k, identifier: "inbox-kind-" + k.rawValue) { selection = k }
            }
        }
        .padding(.horizontal, -MB.Space.page)
    }
}
