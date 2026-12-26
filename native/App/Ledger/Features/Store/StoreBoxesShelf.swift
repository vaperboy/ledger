import SwiftUI
import Simulation

struct StoreBoxesShelf: View {
    var title: String
    var kinds: [BoxKind]
    var note: String = ""
    var see: (BoxKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !note.isEmpty { Text(note).storeText(.body, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true).padding(.bottom, MB.Space.s) }
            ForEach(kinds, id: \.self) { (kind: BoxKind) in
                row(kind)
                if kind != kinds.last { Rectangle().fill(MBStoreTone.ink.opacity(0.12)).frame(height: 1) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func row(_ kind: BoxKind) -> some View {
        Button { MBHaptics.play(.tick); see(kind) } label: {
            HStack(spacing: MB.Space.m) {
                BoxPicture(kind: kind, size: 56)
                    .mbDrop(0.5, radius: 10, y: 8)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(kind.title).storeText(.name)
                    Text(StoreChances.headline(kind)).storeText(.note, MBStoreTone.soft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBCoin(size: 18)
                Text(kind.price.whole).storeText(.name).monospacedDigit().fixedSize()
            }
            .padding(.vertical, MB.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.title + ", " + StoreText.gold(kind.price) + ", " + StoreOdds.line(kind))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-box-" + kind.rawValue)
    }
}
