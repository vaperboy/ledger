import SwiftUI

struct GoalsFinishedCard: View {
    let lines: [GoalLineSummary]
    let total: Int
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                guard !lines.isEmpty else { return }
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) { open.toggle() }
            } label: {
                MBRow(title: "Finished", subtitle: "\(lines.count) of \(total) first steps done", leading: { MBIconWell(icon: .check) }, trailing: {
                    if !lines.isEmpty {
                        MBIconView(.chevron, size: 14, color: MB.inkSoft).rotationEffect(.degrees(open ? 90 : 0))
                    }
                })
            }
            .buttonStyle(MBPressStyle())
            .accessibilityValue(open ? "Shown" : "Hidden")
            .accessibilityIdentifier("goals-finished")
            if open {
                ForEach(lines) { (l: GoalLineSummary) in
                    MBHairline()
                    MBRow(title: l.title, subtitle: l.detail, leading: { MBIconView(.check, size: 16, color: MB.gain) }, trailing: { EmptyView() })
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
