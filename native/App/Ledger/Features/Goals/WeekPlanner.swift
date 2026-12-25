import SwiftUI

struct WeekPlanner: View {
    let days: [Double?]
    let current: Int

    var body: some View {
        MBCardSection("Your game week") {
            MBBarSlots(values: days, labels: ["M", "T", "W", "T", "F", "S", "S"], currentIndex: current, spoken: "Days played this week")
        }
    }
}
