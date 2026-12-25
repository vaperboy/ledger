import SwiftUI
import GameCore
import Countries
import Property
import LateGame
import Simulation

struct PlaceLandSection: View {
    var place: CityPlaceRead
    var read: CityMapRead
    var protect = true
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    var body: some View {
        let rows: [CityLandRow] = store.memo("panel.land.\(place.id).\(CityShared.shared.revision)") { $0.cityLand(place.id, in: read) } ?? []
        if !rows.isEmpty { CityLandRows(rows: rows) }
        if place.status == .mine, let ref = store.engine?.areaRef(placeID: place.id), let status = store.engine?.areaStatus(ref) {
            if let weeks = status.surveyReadyInWeeks {
                BuildNote(text: weeks == 1 ? "The survey is out. The result comes next week." : "The survey is out. The result comes in \(weeks) weeks.")
                    .accessibilityIdentifier("city-survey-wait")
            }
            if status.canSurvey {
                Button("Survey for \(store.engine?.homeCurrency.amount(Double(status.surveyCost)) ?? "")") {
                    if store.act({ (e: inout GameEngine) in e.surveyLand(ref) }) != true { store.show("Not enough cash for the survey.", tone: "warn") }
                    else if let service = online?.service, online?.isSignedIn == true {
                        Task {
                            do { try await service.citySurvey(place: place.id) } catch { store.show("The survey is paid for, but the city did not record it. " + CityWords.refusal(error), tone: "warn") }
                        }
                    }
                }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-survey")
            }
            if protect {
                Button(CityPlaceWords.protect(floorM2: place.place.floorM2)) { store.push(.cityMeasures(placeID: place.id)) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-protect")
            }
        }
    }
}

struct PlotMorePage: View {
    let plotID: Int
    @Environment(GameStore.self) private var store

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }

    var body: some View {
        let plot: BuildPlotRead? = store.buildPlotNow(plotID)
        let spot: (key: CityKey, placeID: String)? = plot.flatMap { store.cityKey(of: $0.ref) }
        let read: CityMapRead? = spot.flatMap { store.cityMapSummary($0.key)?.read }
        let place: CityPlaceRead? = spot.flatMap { (s: (key: CityKey, placeID: String)) -> CityPlaceRead? in read?.place(s.placeID) }
        VStack(spacing: 0) {
            PlacePageHeader(title: "More about this plot", subtitle: store.engine?.cityPlace(of: ref)?.address ?? plot?.district ?? "")
            MBScroll(lazy: false) {
                if let plot {
                    VStack(alignment: .leading, spacing: MB.Space.l) {
                        if let place, let read { goodAndBad(store.cityWhy(read, placeID: place.id), passing: place.place.footfall) }
                        worth(plot, place: place)
                        rows(plot, place: place, spot: spot)
                        if let place, let read { extras(plot, place: place, read: read, spot: spot) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    BuildNote(text: "This plot is no longer in your list.")
                }
            }
        }
        .buildPage()
        .mbPageLook(MBAppLook.city)
        .accessibilityIdentifier("plot-more-page")
    }

    @ViewBuilder private func goodAndBad(_ reasons: [CityReason], passing: Int) -> some View {
        if !reasons.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Good and bad here").mbFace(17, 800).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: MB.Space.s)
                    Text("\(reasons.filter { $0.good }.count) good, \(reasons.filter { !$0.good }.count) bad").mbFace(13, 500, MB.inkSoft)
                }
                ForEach(Array(reasons.enumerated()), id: \.offset) { (_: Int, reason: CityReason) in
                    CityAreaRow(icon: reason.good ? .check : .close, tint: reason.good ? MB.gain : MB.loss, title: reason.text,
                                detail: PlotWords.meaning(reason, passing: passing))
                }
            }
            .accessibilityIdentifier("city-reasons")
        }
    }

    private func worth(_ plot: BuildPlotRead, place: CityPlaceRead?) -> some View {
        let gap: Double = plot.value - plot.paid
        let step: Int = CityTuning.bundled.rules.emptyPlotStepPercent
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("What it is worth").mbFace(17, 800).accessibilityAddTraits(.isHeader)
            line("Worth today", "about \(store.buildMoney(plot.value))",
                 note: gap == 0 ? "" : "\(store.buildMoney(abs(gap))) \(gap > 0 ? "more" : "less") than you paid", tint: gap > 0 ? MB.gain : MB.loss)
            line("You paid", store.buildMoney(plot.paid))
            if let place {
                line("Land tax", "\(store.buildMoney(Double(place.monthlyLandTax))) a month",
                     note: "goes up \(step == 25 ? "by a quarter" : "by \(Figures.percentPoints(Double(step), decimals: 0))") each empty month")
            }
            line("Building", plot.projectID == nil ? "none yet" : "being built", note: plot.projectID == nil ? "room for customers comes with it" : "")
            CityDisclosureRow(title: "How land tax works", identifier: "city-tax-rules") { BuildNote(text: CityPlaceWords.taxRules()) }
        }
    }

    private func line(_ label: String, _ value: String, note: String = "", tint: Color = MB.inkSoft) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(alignment: .top, spacing: MB.Space.s) {
                Text(label).mbFace(15, 500, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(value).mbFace(15, 800, MB.ink, .figure).multilineTextAlignment(.trailing)
                    if !note.isEmpty { Text(note).mbFace(13, 500, tint).multilineTextAlignment(.trailing) }
                }
            }
            .padding(.vertical, MB.Space.s)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func rows(_ plot: BuildPlotRead, place: CityPlaceRead?, spot: (key: CityKey, placeID: String)?) -> some View {
        VStack(spacing: 0) {
            if let place {
                let fit: Int = BuildingKind.allCases.filter { place.refusal(building: $0) == nil }.count
                PlaceLinkRow(icon: .building, title: "What you can build",
                             detail: "\(fit) buildings fit here, \(BuildingKind.allCases.count - fit) do not", identifier: "plot-fits") {
                    store.push(.designBuilding(plotID))
                }
            }
            if let spot {
                PlaceLinkRow(icon: .shield, title: "Protect the plot", detail: "Alarm, cameras, flood barrier", identifier: "city-protect") {
                    store.push(.cityMeasures(placeID: spot.placeID))
                }
            }
        }
    }

    @ViewBuilder private func extras(_ plot: BuildPlotRead, place: CityPlaceRead, read: CityMapRead, spot: (key: CityKey, placeID: String)?) -> some View {
        PlaceLandSection(place: place, read: read, protect: false)
        if let spot {
            if let reputation = store.engine?.state.areaReputationRead(cityID: spot.key.cityID, countryCode: spot.key.countryCode) {
                CityReputationRows(read: reputation)
            }
            FundingPlaceSection(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID, emptyPlot: CityPlaceWords.offersFunding(mine: true, floorM2: 0, ownLand: place.holder?.tenure == .own && place.holder?.companyKey == nil, building: plot.projectID != nil), mine: true)
            CityNeighbourActions(town: spot.key, place: place)
        }
    }
}
