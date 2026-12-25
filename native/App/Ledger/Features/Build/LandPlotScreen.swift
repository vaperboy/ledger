import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct LandUseLine: Equatable, Sendable, Identifiable {
    var title: String
    var value: String
    var id: String { title }
}

struct LandPlotSummary: ScreenSummary {
    var cityName: String = ""
    var size: Double = 0
    var price: Double = 0
    var costs: [LandUseLine] = []
    var builds: [PlotChoiceRead] = []
    var ground: GroundSize?
    var worths: [BuildWorthRead] = []
    var lets: [LandUseLine] = []
    var refusal: String?
    var seller: String = ""

    static func make(_ e: GameEngine, city: String, district: String, kind: BuildingKind) -> LandPlotSummary {
        var s = LandPlotSummary()
        let cur: Currency = e.homeCurrency
        s.cityName = e.buildCities().first { $0.id == city }?.name ?? ""
        s.size = e.plotOffers(cityID: city, kind: kind).first { $0.district == district }?.sizeM2 ?? 0
        switch e.quotePlotContract(cityID: city, district: district, intendedKind: kind) {
        case .failure(let why):
            s.refusal = why.message
        case .success(let quote):
            s.price = quote.cashPrice
            s.seller = quote.sellerName
            let shown: [Double] = cur.shownParts(quote.lines.map(\.amount), total: quote.cashPrice)
            s.costs = zip(quote.lines, shown).map { (line: ContractCostLine, amount: Double) -> LandUseLine in
                LandUseLine(title: ContractWords.lineTitle(line), value: BuildText.money(amount, cur))
            }
        }
        if let trial = PlotTrial.make(e, city: city, district: district, kind: kind) {
            s.builds = PlotTrial.choices(trial.engine, plot: trial.ref)
            s.ground = trial.engine.buildPlot(trial.ref.id)?.ground
            s.worths = s.builds.compactMap { (c: PlotChoiceRead) -> BuildWorthRead? in
                trial.engine.buildWorth(plot: trial.ref, kind: c.kind, floors: c.floorsLow)
            }
            s.lets = trial.engine.plotUses(trial.ref).compactMap { (u: PlotUseRead) -> LandUseLine? in
                u.blocked == nil ? LandUseLine(title: u.use.buildTitle, value: "\(BuildText.money(u.fairRent, cur)) a month") : nil
            }
        }
        return s
    }
}

struct LandPlotScreen: View {
    let city: String
    let district: String
    let kind: BuildingKind
    @Environment(GameStore.self) private var store

    var body: some View {
        let cityID: String = city
        let area: String = district
        let chosen: BuildingKind = kind
        let summary: LandPlotSummary = store.summary("build.landPlot.\(cityID).\(area).\(chosen.rawValue)") { (e: GameEngine) -> LandPlotSummary in
            LandPlotSummary.make(e, city: cityID, district: area, kind: chosen)
        } ?? LandPlotSummary()
        MBScroll {
            PlotSurvey(ground: summary.ground, headline: BuildText.size(summary.size), caption: "Empty land")
                .padding(.horizontal, -MB.Space.page)
                .overlay(alignment: .topLeading) { BuildFloatingBack() }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Plot in \(district)").mbFace(22, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
                BuildNote(text: summary.seller.isEmpty ? summary.cityName : "\(summary.cityName), sold by \(summary.seller)")
            }
            costs(summary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.m) { options(summary) }
                VStack(spacing: MB.Space.s) { options(summary) }
            }
            worths(summary)
            if let why = summary.refusal { BuildNote(text: why, color: MB.caution) }
            Button("Read the contract") {
                MBHaptics.play(.tick)
                store.push(.contractDeal(.plot(city: city, district: district, kind: kind)))
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(summary.refusal != nil)
            .accessibilityIdentifier("plot-read")
        }
        .buildPage()
    }

    private func costs(_ summary: LandPlotSummary) -> some View {
        VStack(spacing: 0) {
            ForEach(summary.costs) { (l: LandUseLine) in BuildLine(label: l.title, value: l.value) }
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Price").mbFace(15, 700)
                Spacer(minLength: MB.Space.s)
                Text(store.buildMoney(summary.price)).mbFace(26, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
            }
            .frame(minHeight: MB.Space.touch)
            .accessibilityElement(children: .combine)
        }
    }

    private func worths(_ summary: LandPlotSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if !summary.worths.isEmpty {
                Text("What you could build").mbFace(17, 700).accessibilityAddTraits(.isHeader)
                BuildNote(text: "Smallest size, basic finish, at today's rents.")
            }
            ForEach(summary.worths, id: \.kind) { (w: BuildWorthRead) in
                BuildWorthCard(worth: w, title: "\(w.kind.title), \(BuildText.floors(w.floors))", identifier: "plot-worth-\(w.kind.rawValue)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func options(_ summary: LandPlotSummary) -> some View {
        if let build = summary.builds.first(where: { $0.kind == kind }) ?? summary.builds.first {
            option("You can build", "\(build.kind.title), \(BuildText.floorRange(build.floorsLow, build.floorsHigh))")
        }
        if let best = summary.lets.first {
            option("Or rent it out for", best.value)
        }
    }

    private func option(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbFace(12, 500, MB.inkSoft)
            Text(value).mbFace(13, 700).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBAppLook.land.surface))
        .accessibilityElement(children: .combine)
    }
}
