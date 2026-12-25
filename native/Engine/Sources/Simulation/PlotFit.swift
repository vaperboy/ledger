import GameCore
import Countries
import Property

public enum PlotFit {
    public static func refusal(_ kind: BuildingKind, at place: CityPlace, country: String, city: String) -> String? {
        CityZones.category(kind).flatMap { CityZones.refusal($0, at: place, country: country, city: city) }
    }
}

extension BuildRules {
    func fitRefusal(_ s: GameState, kind: BuildingKind, plot: Plot, of ref: AssetRef) -> String? {
        if let record = s.holdings.record(ref), let id = s.cityPlaceID(of: ref),
           let profile = s.cityProfile(of: record, data: data), let place = CityLayout.place(id: id, city: profile) {
            return PlotFit.refusal(kind, at: place, country: plot.country, city: plot.city)
        }
        return s.zoneRefusal(kind, plot: plot, of: ref, floors: max(property.spec(for: kind).floorsMin, CityZones.zone(s.plotZoneSpot(plot, of: ref, kind: kind).area).flatsFrom))
    }
}
