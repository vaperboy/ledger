enum SettingsAlertSection: String, CaseIterable, Identifiable {
    case business = "Your business"
    case market = "Buying and selling"
    case people = "People and rankings"

    var id: String { rawValue }

    var categories: [PushCategory] {
        switch self {
        case .business: return [.events, .daily, .money, .property, .rewards, .board, .supplier, .delivery, .contracts, .franchise]
        case .market: return [.sale, .bid, .auction, .shares, .city]
        case .people: return [.gift, .friends, .messages, .rank, .race]
        }
    }

    static func clock(_ hour: Int) -> String {
        (hour < 10 ? "0\(hour)" : "\(hour)") + ":00"
    }

    static var quietHours: String { clock(PushPlanner.quietFromHour) + " to " + clock(PushPlanner.quietUntilHour) }
}
