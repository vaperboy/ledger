import Foundation
import GameCore

enum DayWords {
    static func cause(_ group: DayCauseGroup, up: Bool, today: DaySample, normal: [DaySample], weekday: Int) -> String {
        let t = today.trace
        switch group {
        case .weather:
            switch t?.weather ?? "" {
            case "rain": return "it rained"
            case "storm": return "of a storm"
            case "snow": return "it snowed"
            case "heat": return "it was very hot"
            case "cold": return "it was very cold"
            case "sun": return "the sun was out"
            default: return "of the weather"
            }
        case .weekday: return "\(GameEngine.weekdayNames[weekday])s are \(up ? "busy" : "quiet")"
        case .closed: return "you are closed on \(GameEngine.weekdayNames[weekday])s"
        case .season: return "of the time of year"
        case .marketing: return up ? "more people know about you" : "fewer people remember your adverts"
        case .reviews: return up ? "your good name brought more people" : "your good name slipped"
        case .rivals: return up ? "rivals took fewer of your customers" : "rivals took more of your customers"
        case .events: return up ? "something in town helped" : "something in town hurt"
        case .road: return up ? "the road outside cleared" : "the road outside was jammed"
        case .machines: return up ? "the broken machine works again" : "a machine was broken"
        case .economy: return up ? "people had more money to spend" : "people had less money to spend"
        case .place: return up ? "your spot brought more people" : "your spot brought fewer people"
        case .price:
            let changed = normal.compactMap(\.trace).last.map { abs($0.price - (t?.price ?? 0)) > 0.005 } ?? false
            let moved = changed || abs(DayCauses.mean(normal.compactMap(\.trace).map(\.price)) - (t?.price ?? 0)) > 0.005
            if moved { return up ? "of your new prices" : "your new prices cost you" }
            return up ? "your prices beat those nearby" : "your prices looked high next to others"
        case .supplies: return up ? "your supplies got cheaper" : "your supplies got dearer"
        case .capacity:
            if up {
                guard !today.newStaff.isEmpty else { return "you could serve more people" }
                let hadQueue = normal.compactMap(\.trace).contains { $0.wanted > $0.sold + 0.5 }
                return "the new \(today.newStaff) " + (hadQueue ? "cut the queue" : "served more people")
            }
            if let who = today.sick.first { return "\(who) was off sick" }
            if let last = normal.last, today.staff.count < last.staff.count { return "you had fewer people working" }
            return "you could serve fewer people"
        case .stock: return up ? "your shelves stayed full" : "you ran out of stock"
        case .costs: return up ? "you had fewer extra costs" : "of a fine or a loss"
        case .move: return "of your \(today.moveName.lowercased())"
        case .visit: return "of a \(today.visitName.lowercased())"
        }
    }
}
