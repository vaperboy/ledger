import SwiftUI
import GameCore
import Simulation

extension BuildRootSummary {
    func rent(_ ref: AssetRef?) -> Double? {
        guard let ref else { return nil }
        return things.first { $0.ref == ref && $0.monthlyRent > 0 }?.monthlyRent
    }

    func listed(_ filter: PropertyFilter, shown: [AssetRef]) -> [PropertyThing] {
        let held: [AssetRef] = shown
        return things.filter { (t: PropertyThing) -> Bool in filter.keeps(t) && (!held.contains(t.ref) || t.isSite || t.frozen) }
    }

    func towns(_ listed: [PropertyThing], besides cityID: String) -> [String: String] {
        var out: [String: String] = [:]
        let wanted: Set<String> = Set(listed.map(\.id))
        for city in cities where city.id != cityID {
            for thing in city.things where wanted.contains(thing.id) { out[thing.id] = city.name }
        }
        return out
    }
}

struct CityPropertyTop: View {
    var property: BuildRootSummary
    @Binding var filter: PropertyFilter
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Worth \(store.compact(property.totalValue)) \u{00B7} \(store.compact(property.monthlyRent)) a month in rent")
                .mbFace(14, 700).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("city-property-worth")
            MBHScroll {
                HStack(spacing: MB.Space.s) {
                    ForEach(PropertyFilter.offered(property.things), id: \.self) { (f: PropertyFilter) in
                        BuildChip(title: "\(f.rawValue) \(property.things.filter { f.keeps($0) }.count)", selected: f == filter, identifier: "build-filter-\(f.rawValue)") { filter = f }
                    }
                }
            }
            .onChange(of: PropertyFilter.offered(property.things)) { _, now in
                if !now.contains(filter) { filter = .all }
            }
        }
    }
}

struct CityPropertyThings: View {
    var property: BuildRootSummary
    var filter: PropertyFilter
    var shown: [AssetRef]
    var cityID: String
    var crew: () -> Void

    var body: some View {
        let listed: [PropertyThing] = property.listed(filter, shown: shown)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(PropertyGroup.allCases, id: \.self) { (group: PropertyGroup) in
                let things: [PropertyThing] = listed.filter { $0.group == group }
                if !things.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.rawValue).mbFace(13, 700, MB.inkSoft).accessibilityAddTraits(.isHeader)
                        BuildThingRows(things: things, towns: property.towns(things, besides: cityID))
                    }
                }
            }
            if property.builders > 0 {
                Button("Builder crew, \(property.builders)", action: crew)
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("build-crew")
            }
        }
    }
}
