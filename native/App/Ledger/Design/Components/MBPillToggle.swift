import SwiftUI

struct MBPillToggle<T: Hashable>: View {
    @Binding var selection: T
    let items: [T]
    let title: (T) -> String
    let identifier: (T) -> String
    let label: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { (item: T) in
                let on = item == selection
                Button {
                    guard !on else { return }
                    MBHaptics.play(.select)
                    withAnimation(MBMotion.pill) { selection = item }
                } label: {
                    Text(title(item))
                        .mbText(.buttonS, color: on ? MB.brassHi : MB.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 30)
                        .background {
                            if on {
                                Capsule().fill(MBInk(MB.buttonTint))
                                Capsule().strokeBorder(MBInk(MB.brass), lineWidth: MB.Stroke.hair)
                            }
                        }
                        .frame(minHeight: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier(identifier(item))
            }
        }
        .padding(.horizontal, 3)
        .background(Capsule().strokeBorder(MBInk(MB.hairStrong), lineWidth: MB.Stroke.hair).frame(height: 36))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
