import SwiftUI

struct StreakCard: View {
    let streak: StreakSummary

    var body: some View {
        MBCardSection("Streak") {
            MBRow(title: "Days in a row", subtitle: streak.note, leading: {
                MBIconWell(icon: .flame, color: streak.days > 0 ? MB.caution : MB.inkFaint)
            }, trailing: {
                Text(streak.days == 1 ? "1 day" : "\(streak.days) days").mbText(.rowFigure).monospacedDigit()
            })
        }
    }
}
