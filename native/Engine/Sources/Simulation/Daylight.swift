import Foundation
import GameCore
import Countries

public enum Daylight {
    private static let monthDays = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]

    public static func dayOfYear(month: Int, day: Int) -> Int { monthDays[max(0, min(11, month))] + day }

    public static func sunsetHour(latitude: Double, dayOfYear: Int) -> Double? {
        let rad: Double = Double.pi / 180
        let tilt: Double = -23.44 * rad * cos(2 * Double.pi * Double(dayOfYear + 10) / 365)
        let across: Double = -tan(latitude * rad) * tan(tilt)
        guard abs(across) <= 1 else { return nil }
        return 12 + acos(across) / rad / 15
    }

    public static func clock(_ hour: Double) -> String {
        let minutes: Int = Int(saturating: (hour * 6).rounded()) * 10
        return String(format: "%d:%02d", (minutes / 60) % 24, minutes % 60)
    }
}

public extension GameEngine {
    func sunsetTime() -> String? {
        guard let place = CountryTraits.capital(homeCountry.code) else { return nil }
        let today = GameCalendar.date(week: state.week, dayOffset: state.day)
        return Daylight.sunsetHour(latitude: place.lat, dayOfYear: Daylight.dayOfYear(month: today.month, day: today.day)).map(Daylight.clock)
    }
}
