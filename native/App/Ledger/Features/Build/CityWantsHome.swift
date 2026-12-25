import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CityWantsSummary: ScreenSummary {
    var seekers: [CityHomeSeeker] = []
}

struct CityWantsHome<Between: View>: View {
    var place: CityPlaceRead
    var price = ""
    var close: (() -> Void)? = nil
    var build: () -> Void
    @ViewBuilder var between: () -> Between
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: CityWantsSummary? = store.summary("city.wants.\(place.id)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityWantsSummary in
            CityWantsSummary(seekers: e.cityWantsHome(placeID: place.id))
        }
        let seekers: [CityHomeSeeker] = held?.seekers ?? []
        VStack(alignment: .leading, spacing: 0) {
            if !seekers.isEmpty {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(CityWantsWords.headline).mbFace(17, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
                        Text(CityPlaceWords.heading(place)).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                        Text(CityPlaceWords.plotSize(landM2: place.place.landM2, price: price)).mbFace(12, 500, MB.inkSoft)
                        if place.place.starter {
                            Text(CityPlaceWords.reserved).mbFace(12, 700, MB.brass).lineLimit(2).accessibilityIdentifier("city-reserved")
                        }
                    }
                    Spacer(minLength: MB.Space.s)
                    if let close {
                        Button(action: close) {
                            MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                                .frame(width: MB.Space.touch, height: MB.Space.touch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityLabel("Close")
                        .accessibilityIdentifier("city-place-close")
                    }
                }
                .padding(.bottom, MB.Space.s)
                Text(CityWantsWords.caption).mbFace(12, 700, MB.inkSoft).padding(.bottom, MB.Space.xs)
                ForEach(seekers) { (seeker: CityHomeSeeker) in
                    VStack(spacing: 0) {
                        Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
                        HStack(spacing: MB.Space.l) {
                            MBIconView(CityWantsWords.icon(seeker.stage), size: MB.Icon.m, color: MB.inkSoft)
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text(CityWantsWords.title(seeker.stage)).mbText(.name, color: MB.ink)
                                Text(seeker.note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: MB.Space.s)
                            Text("\(seeker.outOfHundred)").mbText(.rowFigure, color: MB.ink)
                        }
                        .padding(.vertical, MB.Space.xs)
                        .accessibilityElement(children: .combine)
                    }
                }
                between()
                Button("See the plot", action: build)
                    .buttonStyle(BuildButtonStyle())
                    .padding(.top, MB.Space.s)
                    .accessibilityIdentifier("city-see")
            } else {
                between()
                Button("See the plot", action: build)
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-see")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-wants")
    }
}

enum CityWantsWords {
    static let headline = "Who would live here"
    static let caption = "Out of every 100 who would move in"

    static func icon(_ stage: CityLifeStage) -> MBIcon {
        switch stage {
        case .family: return .people
        case .worker: return .building
        case .older: return .home
        case .student: return .bed
        }
    }

    static func title(_ stage: CityLifeStage) -> String {
        switch stage {
        case .family: return "Families"
        case .worker: return "Small flats for workers"
        case .older: return "Quiet homes for older people"
        case .student: return "Cheap student rooms"
        }
    }

    static func button(_ stage: CityLifeStage) -> String {
        switch stage {
        case .family: return "Build family flats"
        case .worker: return "Build small flats"
        case .older: return "Build quiet homes"
        case .student: return "Build student rooms"
        }
    }
}
