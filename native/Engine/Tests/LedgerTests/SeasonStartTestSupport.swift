import Foundation
@testable import Simulation

enum SeasonStartForTests {
    static func runningNow() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        SeasonStart.shared.replace(formatter.string(from: Date().addingTimeInterval(-10 * 86_400)))
    }

    static func usual() { SeasonStart.shared.replace(nil) }
}
