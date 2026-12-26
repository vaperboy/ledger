import SwiftUI
import GameCore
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
            if protect && LaterFeatures.offers(.placeProtection) {
                Button(CityPlaceWords.protect(floorM2: place.place.floorM2)) { store.push(.cityMeasures(placeID: place.id)) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-protect")
            }
        }
    }
}
