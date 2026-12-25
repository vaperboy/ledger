import SwiftUI

struct TallyCard: View {
    let total: Int
    let done: Int
    let period: String
    let claimed: [String]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                guard !claimed.isEmpty else { return }
                withAnimation(MBMotion.enter) { open.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBTermCapsules(total: total, done: done)
                    Text("\(done) of \(total) done \(period)").mbText(.caption, color: MB.inkSoft).monospacedDigit()
                        .contentTransition(.numericText(value: Double(done)))
                        .animation(MBMotion.roll, value: done)
                }
                .frame(maxWidth: .infinity, minHeight: 64 - 2 * MB.Space.card, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            if open {
                ForEach(claimed, id: \.self) { (t: String) in
                    MBRow(title: t, leading: { MBIconView(.check, size: 16, color: MB.gain) }, trailing: { EmptyView() })
                }
                .transition(.opacity)
            }
        }
        .mbCard()
        .accessibilityIdentifier("goals-tally")
    }
}
