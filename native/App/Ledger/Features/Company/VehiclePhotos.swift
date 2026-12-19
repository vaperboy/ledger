import Foundation

enum VehiclePhotos {
    static func vehicle(model: String) -> String {
        switch model {
        case "van_s", "van_l", "ev_van", "van_box", "taxi_xl", "minibus", "foodtruck": return "techpro-van"
        case "pickup": return "techpro-pickup"
        case "car_s", "car_ev", "taxi_ev", "taxi_cmf": return "techpro-car"
        case "car_lux", "taxi_prm": return "techpro-premium"
        default: return ""
        }
    }
}
