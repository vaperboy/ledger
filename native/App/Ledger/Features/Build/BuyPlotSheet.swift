import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct BuyPlotSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var cityID: String = ""
    @State private var kind: BuildingKind
    @State private var district: String = "Outskirts"

    init(kind: BuildingKind = .house) { _kind = State(initialValue: kind) }

    var body: some View {
        let engine: GameEngine? = store.engine
        let city: String = cityID.isEmpty ? (engine?.homeBuildCityID ?? "") : cityID
        let offers: [PlotOfferRead] = engine?.plotOffers(cityID: city, kind: kind) ?? []
        let offer: PlotOfferRead? = offers.first { (o: PlotOfferRead) -> Bool in o.district == district }
        let why: BuildRefusal? = engine?.buyPlotRefusal(cityID: city, district: district, kind: kind)
        let contractRefused: Bool = engine.map { (e: GameEngine) -> Bool in
            if case .failure = e.quotePlotContract(cityID: city, district: district, intendedKind: kind) { return true }
            return false
        } ?? true
        let land: LandRead? = engine?.landRead()
        let landName: String = land?.countryName ?? ""
        let whyText: String? = why == .noLandLeft ? "No land of this size is on sale in \(landName)" : why?.message
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Land is sold in the size the building needs. The plot stays yours until you build on it or sell it.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if let land {
                Text("Land on sale in \(land.countryName): \(Figures.percent(land.share, decimals: 0)) left").mbText(.caption, color: MB.inkSoft)
                    .accessibilityIdentifier("land-left")
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("What will you build?").mbText(.overline, color: MB.inkFaint)
                WrapRow(spacing: MB.Space.s) {
                    ForEach(BuildingKind.allCases, id: \.self) { (k: BuildingKind) in
                        MBChip(title: k.title, icon: k.icon, isSelected: k == kind) { kind = k }
                    }
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("City").mbText(.overline, color: MB.inkFaint)
                WrapRow(spacing: MB.Space.s) {
                    ForEach(engine?.buildCities() ?? [], id: \.id) { (c: BuildCityRead) in
                        MBChip(title: c.name, isSelected: c.id == city) { cityID = c.id }
                    }
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("District").mbText(.overline, color: MB.inkFaint)
                ForEach(offers) { (o: PlotOfferRead) in
                    MBChoiceRow(
                        title: o.district, subtitle: "\(Int(saturating: o.sizeM2.rounded())) m\u{00B2} \u{00B7} land value index \(o.valueIndex.formatted(.number.precision(.fractionLength(2))))",
                        trailing: store.compact(o.price), selected: o.district == district
                    ) { district = o.district }
                    .accessibilityIdentifier("plot-district-\(o.district)")
                }
            }
        }
        .mbSheetFooter {
            VStack(spacing: MB.Space.s) {
                if contractRefused, let whyText {
                    Text(whyText).mbText(.caption, color: MB.caution).multilineTextAlignment(.center)
                }
                Button("Continue \u{00B7} \(offer.map { store.compact($0.price) } ?? "")") {
                    popupClose?()
                    store.push(.contractDeal(.plot(city: city, district: district, kind: kind)))
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(offer == nil || contractRefused)
                .accessibilityIdentifier("plot-continue")
            }
        }
    }
}
