import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

struct CityWantsSummary: ScreenSummary {
    var seekers: [CityHomeSeeker] = []
}

enum CityWantsWords {
    static let headline = "Who wants to live here, and why"

    static func title(_ stage: CityLifeStage) -> String {
        switch stage {
        case .family: return "Families"
        case .worker: return "Workers"
        case .older: return "Older people"
        case .student: return "Students"
        }
    }

    static func share(_ people: Int) -> String { "\(people) of 100" }

    static func age(_ stage: CityLifeStage) -> Int {
        switch stage {
        case .family: return 36
        case .worker: return 29
        case .older: return 67
        case .student: return 21
        }
    }
}

extension GameStore {
    func citySeekers(placeID: String) -> [CityHomeSeeker] {
        let held: CityWantsSummary? = summary("city.wants.\(placeID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityWantsSummary in
            CityWantsSummary(seekers: e.cityWantsHome(placeID: placeID))
        }
        return held?.seekers ?? []
    }
}

struct CitySeekerFace: View {
    var seeker: CityHomeSeeker
    var place: CityPlaceRead
    var size: MBPortrait.Size = .m

    var body: some View {
        CityFace(art: CityFaces.art(name: CityWantsWords.title(seeker.stage), age: CityWantsWords.age(seeker.stage), key: "\(place.id).\(seeker.id)", country: place.countryCode),
                 name: CityWantsWords.title(seeker.stage), size: size)
    }
}

struct CitySeekerList: View {
    var place: CityPlaceRead
    var seekers: [CityHomeSeeker]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CityWantsWords.headline).mbFace(15, 800, MB.brass).padding(.bottom, MB.Space.xs).accessibilityAddTraits(.isHeader)
            ForEach(seekers) { (seeker: CityHomeSeeker) in
                VStack(spacing: 0) {
                    Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
                    HStack(spacing: MB.Space.m) {
                        CitySeekerFace(seeker: seeker, place: place)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(CityWantsWords.title(seeker.stage)).mbFace(16, 700, MB.ink)
                            Text(seeker.note).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: MB.Space.s)
                        Text(CityWantsWords.share(seeker.outOfHundred)).mbFace(15, 800, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.vertical, MB.Space.s)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-wants")
    }
}
