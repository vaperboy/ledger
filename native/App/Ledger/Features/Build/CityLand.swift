import Foundation

struct CityLand: Equatable, Sendable {
    var peaks: [String]
    var peakScale: Double
    var woods: [String]
    var woodShare: Int
    var trees: [String]
    var coast: Bool

    var foothills: [String] { peaks.contains { $0.hasPrefix("mountain.fjord") || $0 == "mountain.alp" || $0 == "mountain.glacierridge" } ? ["hill.rockypine", "rock.granite", "hill.rockypine"] : peaks }

    static func of(_ country: String) -> CityLand {
        let north: [String] = ["forest.spruce", "forest.spruce", "forest.birch"]
        let leaf: [String] = ["forest.edge", "forest.birch"]
        switch country {
        case "NO": return CityLand(peaks: ["mountain.fjordpeak", "mountain.fjordridge", "mountain.fjordtwin", "mountain.glacierridge"], peakScale: 0.55,
                                   woods: north, woodShare: 90, trees: ["prop.spruce", "prop.birch", "tree.linden"], coast: true)
        case "CH": return CityLand(peaks: ["mountain.alp", "mountain.glacierridge"], peakScale: 0.6, woods: north, woodShare: 70,
                                   trees: ["tree.linden", "prop.spruce"], coast: false)
        case "SE", "FI": return CityLand(peaks: ["hill.rockypine", "rock.granite"], peakScale: 0.5, woods: north, woodShare: 95,
                                         trees: ["prop.birch", "prop.spruce", "tree.linden"], coast: true)
        case "DK", "NL": return CityLand(peaks: ["hill.hedges"], peakScale: 0.35, woods: leaf, woodShare: 25, trees: ["tree.linden"], coast: true)
        case "LT": return CityLand(peaks: ["hill.hedges"], peakScale: 0.4, woods: ["forest.spruce", "forest.birch", "forest.edge"], woodShare: 65,
                                   trees: ["prop.birch", "tree.linden", "tree.linden"], coast: false)
        case "PL", "DE": return CityLand(peaks: ["hill.hedges", "hill.rockypine"], peakScale: 0.45, woods: leaf + ["forest.spruce"], woodShare: 55,
                                         trees: ["tree.linden", "prop.birch"], coast: false)
        case "UK", "IE": return CityLand(peaks: ["hill.sheep", "hill.hedges"], peakScale: 0.5, woods: leaf, woodShare: 35, trees: ["tree.linden", "tree.plane"], coast: true)
        case "FR": return CityLand(peaks: ["hill.hedges", "hill.sheep", "hill.mediterranean"], peakScale: 0.45, woods: leaf, woodShare: 40, trees: ["tree.plane"], coast: false)
        case "ES": return CityLand(peaks: ["hill.mediterranean", "desert.mesa"], peakScale: 0.55, woods: ["forest.edge"], woodShare: 20,
                                   trees: ["tree.olive", "tree.umbrellapine", "tree.datepalm"], coast: true)
        case "IT": return CityLand(peaks: ["hill.mediterranean", "mountain.alp"], peakScale: 0.5, woods: leaf, woodShare: 35,
                                   trees: ["tree.umbrellapine", "tree.olive"], coast: true)
        case "US": return CityLand(peaks: ["hill.rockypine"], peakScale: 0.3, woods: ["forest.edge"], woodShare: 25, trees: ["tree.linden", "tree.linden", "tree.maple"], coast: true)
        case "CA": return CityLand(peaks: ["mountain.glacierridge", "hill.rockypine"], peakScale: 0.55, woods: north, woodShare: 75,
                                   trees: ["tree.maple", "prop.spruce"], coast: true)
        case "AU": return CityLand(peaks: ["mountain.outbackdome", "beach.dune"], peakScale: 0.45, woods: ["forest.edge"], woodShare: 15,
                                   trees: ["tree.eucalyptus", "tree.jacaranda"], coast: true)
        case "JP": return CityLand(peaks: ["mountain.volcano", "mountain.subtropical"], peakScale: 0.55, woods: leaf, woodShare: 55, trees: ["tree.ginkgo", "prop.cherry"], coast: true)
        case "KR": return CityLand(peaks: ["mountain.subtropical"], peakScale: 0.55, woods: leaf, woodShare: 55, trees: ["tree.ginkgo", "prop.cherry"], coast: false)
        case "SG": return CityLand(peaks: ["mountain.subtropical"], peakScale: 0.3, woods: ["forest.edge"], woodShare: 40, trees: ["tree.coconut", "tree.jacaranda"], coast: true)
        case "BR": return CityLand(peaks: ["mountain.subtropical", "beach.dune"], peakScale: 0.5, woods: ["forest.edge"], woodShare: 45, trees: ["tree.coconut", "tree.jacaranda"], coast: true)
        case "MX": return CityLand(peaks: ["mountain.desert", "desert.mesa"], peakScale: 0.5, woods: ["forest.edge"], woodShare: 10, trees: ["tree.jacaranda", "tree.datepalm"], coast: false)
        case "AE": return CityLand(peaks: ["desert.dunes", "mountain.desert"], peakScale: 0.5, woods: [], woodShare: 0, trees: ["tree.datepalm"], coast: true)
        default: return CityLand(peaks: ["hill.hedges"], peakScale: 0.4, woods: leaf, woodShare: 40, trees: ["tree.linden"], coast: false)
        }
    }
}
