import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct LandOffer: Equatable, Sendable, Identifiable {
    var district: String
    var valueIndex: Double
    var sizeM2: Double
    var price: Double
    var ground: GroundSize
    var id: String { district }
}

struct BuyLandSummary: ScreenSummary {
    var city: String = ""
    var cityName: String = ""
    var cities: [BuildCityChoice] = []
    var offers: [LandOffer] = []
    var countryName: String = ""
    var landShare: Double = 0
    var refusal: String?
    var floorsLow: Int = 0
    var floorsHigh: Int = 0

    static func make(_ e: GameEngine, city asked: String, kind: BuildingKind, district: String, reads: [String: CityCountryRead] = [:]) -> BuyLandSummary {
        var s = BuyLandSummary()
        let cities: [BuildCityRead] = e.buildCities()
        let towns: [CityTownRow] = CityTownRow.rows(e.cityTownFacts(), reads: reads).forLand(home: e.state.homeCountryCode)
        s.city = towns.landing(asked.isEmpty ? e.homeBuildCityID : asked)
        s.cityName = cities.first { $0.id == s.city }?.name ?? ""
        s.cities = towns.map { (town: CityTownRow) -> BuildCityChoice in BuildCityChoice(town, choosable: town.canSettle) }
        s.offers = e.plotOffers(cityID: s.city, kind: kind).map { (o: PlotOfferRead) -> LandOffer in
            LandOffer(district: o.district, valueIndex: o.valueIndex, sizeM2: o.sizeM2, price: o.price,
                      ground: GroundSize.plot(country: e.state.homeCountryCode, city: s.city, district: o.district, sizeM2: o.sizeM2))
        }
        let land: LandRead? = e.landRead()
        s.countryName = land?.countryName ?? ""
        s.landShare = land?.share ?? 0
        switch e.quotePlotContract(cityID: s.city, district: district, intendedKind: kind) {
        case .success:
            s.refusal = nil
        case .failure(let why):
            let cash: BuildRefusal? = e.buyPlotRefusal(cityID: s.city, district: district, kind: kind)
            s.refusal = cash == .noLandLeft ? "No land of this size is on sale in \(s.countryName)" : cash?.message ?? why.message
        }
        if let trial = PlotTrial.make(e, city: s.city, district: district, kind: kind),
           let found = PlotTrial.choices(trial.engine, plot: trial.ref).first(where: { $0.kind == kind }) {
            s.floorsLow = found.floorsLow
            s.floorsHigh = found.floorsHigh
        }
        return s
    }

    func offer(_ district: String) -> LandOffer? { offers.first { $0.district == district } }

    static func tint(_ offers: [LandOffer], district: String) -> Color {
        let order: [String] = offers.sorted { (a: LandOffer, b: LandOffer) -> Bool in a.valueIndex < b.valueIndex }.map { $0.district }
        let rank: Int = order.firstIndex(of: district) ?? 0
        let ramp: [Color] = MBLandTone.ramp
        return ramp[min(rank, ramp.count - 1)]
    }
}

struct BuyLandScreen: View {
    var kind: BuildingKind?

    var body: some View {
        BuyLandPage(kind: kind).buildPage()
    }
}

private struct BuyLandPage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette
    @State private var cityID = ""
    @State private var kind: BuildingKind
    @State private var district = "Outskirts"
    @State private var choosingCity = false

    init(kind: BuildingKind?) { _kind = State(initialValue: kind ?? .house) }

    var body: some View {
        let city: String = cityID
        let chosen: BuildingKind = kind
        let area: String = district
        let reads: [String: CityCountryRead] = CityTowns.shared.reads
        let summary: BuyLandSummary = store.summary("build.land.\(city).\(chosen.rawValue).\(area)", stamp: "\(CityTowns.shared.revision)") { (e: GameEngine) -> BuyLandSummary in
            BuyLandSummary.make(e, city: city, kind: chosen, district: area, reads: reads)
        } ?? BuyLandSummary()
        GeometryReader { (screen: GeometryProxy) in
            ScrollView {
                VStack(spacing: 0) {
                    map(summary)
                    panel(summary).padding(.top, -MB.Space.stageSide)
                }
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .top) { header(summary, top: screen.safeAreaInsets.top).ignoresSafeArea(edges: .top) }
            .preference(key: MBBarBackingKey.self, value: palette.look.raised)
        }
        .task(id: choosingCity) {
            guard let home = store.engine?.state.homeCountryCode else { return }
            await CityTowns.shared.load([home])
        }
        .mbSheet(isPresented: $choosingCity, title: "Cities", detent: .page) {
            CitiesPage(chosen: summary.city, settle: true) { (id: String) in cityID = id }
        }
    }

    private func header(_ summary: BuyLandSummary, top: CGFloat) -> some View {
        HStack(spacing: MB.Space.xs) {
            MBAppBack()
            Text("Land in \(summary.cityName)").mbFace(15, 800, MB.ink, .title).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            Button("Change city") { choosingCity = true }
                .mbFace(13, 700, MB.brass)
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("land-city")
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.xs)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(palette.look.raised))
        .mbMapShadow()
        .padding(.horizontal, MB.Space.page)
        .padding(.top, max(top, MB.Space.l) + MB.Space.xs)
    }

    private var kinds: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(BuildingKind.allCases, id: \.self) { (k: BuildingKind) in
                    BuildChip(title: k.title, selected: k == kind, identifier: "land-kind-\(k.rawValue)") { kind = k }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func map(_ summary: BuyLandSummary) -> some View {
        let fills: [String: Color] = Dictionary(uniqueKeysWithValues: summary.offers.map { (o: LandOffer) -> (String, Color) in
            (o.district, BuyLandSummary.tint(summary.offers, district: o.district))
        })
        return BuildCityMap(city: summary.city, tint: BuildMapTint(fills: fills, selected: district))
            .frame(maxWidth: .infinity)
            .aspectRatio(BuildMapLayout.size, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    districtButtons(summary, scale: geo.size.width / BuildMapLayout.size.width)
                }
            }
    }

    private func districtButtons(_ summary: BuyLandSummary, scale: CGFloat) -> some View {
        ZStack {
            ForEach(BuildMapLayout.districts(city: summary.city), id: \.name) { (d: BuildMapDistrict) in
                if let offer = summary.offer(d.name) {
                    let middle: CGPoint = BuildMapLayout.centre(d.points)
                    Button {
                        MBHaptics.play(.select)
                        district = d.name
                    } label: {
                        BuildMapLabel(title: d.name, detail: store.compact(offer.price))
                            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .position(x: middle.x * scale, y: middle.y * scale)
                    .accessibilityAddTraits(d.name == district ? .isSelected : [])
                    .accessibilityIdentifier("plot-district-\(d.name)")
                }
            }
        }
    }

    private func panel(_ summary: BuyLandSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("What should fit on it?").mbFace(13, 700)
            kinds
            if let offer = summary.offer(district) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        offerTitle(summary)
                        Spacer(minLength: MB.Space.s)
                        offerPrice(offer)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        offerTitle(summary)
                        offerPrice(offer)
                    }
                }
            }
            landLeft(summary)
            if let why = summary.refusal { BuildNote(text: why, color: MB.caution) }
            Button("See this plot") {
                MBHaptics.play(.tick)
                store.push(.landPlot(summary.city, district, kind))
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(summary.offer(district) == nil || summary.refusal != nil)
            .accessibilityIdentifier("plot-continue")
        }
        .padding(MB.Space.stageSide)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: MBLandShape.sheet, topTrailingRadius: MBLandShape.sheet, style: .continuous).fill(palette.look.raised).mbSheetShadow()
                .padding(.bottom, -MBLandShape.runOff)
        }
    }

    private func offerTitle(_ summary: BuyLandSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(district).mbFace(21, 800, MB.ink, .title)
            if let offer = summary.offer(district) {
                let room: String = summary.floorsHigh > 0 ? ", room for \(BuildText.floorRange(summary.floorsLow, summary.floorsHigh))" : ""
                Text("\(BuildText.size(offer.sizeM2)), \(offer.ground.text)\(room)").mbFace(12, 500, MB.inkSoft)
            }
        }
        .lineLimit(3)
    }

    private func offerPrice(_ offer: LandOffer) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(store.compact(offer.price)).mbFace(21, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
            Text("\(store.buildMoney(offer.price / max(offer.sizeM2, 1))) per m\u{00B2} of land").mbFace(12, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }

    private func landLeft(_ summary: BuyLandSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !BuyLandWords.plenty(summary.landShare) { MBProgressBar(fraction: summary.landShare, tint: MB.brass, height: 6) }
            Text(BuyLandWords.landLeft(summary.landShare, country: summary.countryName)).mbFace(12, 500, MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("land-left")
        }
    }
}

enum BuyLandWords {
    static func plenty(_ share: Double) -> Bool { share > 0.95 }

    static func landLeft(_ share: Double, country: String) -> String {
        plenty(share) ? "Plenty of land left in \(country)" : "Land left: \(Figures.percent(share, decimals: 0))"
    }
}
