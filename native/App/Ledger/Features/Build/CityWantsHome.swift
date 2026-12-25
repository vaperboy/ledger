import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CityWantsSummary: ScreenSummary {
    var seekers: [CityHomeSeeker] = []
}

struct CityWantsHome: View {
    var place: CityPlaceRead
    var price = ""
    var close: (() -> Void)? = nil
    var build: () -> Void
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
                        Text("Looking for a home here").mbText(.pageTitle).accessibilityAddTraits(.isHeader)
                        Text("Free plot, \(place.place.address)" + (price.isEmpty ? "" : ", \(price)")).mbText(.body, color: MB.inkSoft)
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
                ForEach(Array(seekers.enumerated()), id: \.element.id) { (index: Int, seeker: CityHomeSeeker) in
                    VStack(spacing: 0) {
                        Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
                        HStack(spacing: MB.Space.l) {
                            MBIconView(.people, size: MB.Icon.m, color: index == 0 ? MB.gain : MB.inkSoft)
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text(Self.title(seeker.stage)).mbText(.name, color: MB.ink)
                                Text(seeker.note).mbText(.caption, color: MB.inkSoft)
                            }
                            Spacer(minLength: MB.Space.s)
                            Text(Figures.percent(seeker.share, decimals: 0)).mbText(.rowFigure, color: MB.ink)
                        }
                        .padding(.vertical, MB.Space.s)
                        .accessibilityElement(children: .combine)
                    }
                }
                if let first = seekers.first {
                    Button(Self.button(first.stage), action: build)
                        .buttonStyle(BuildButtonStyle())
                        .padding(.top, MB.Space.s)
                        .accessibilityIdentifier("city-see")
                }
            } else {
                Button("See the plot", action: build)
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-see")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-wants")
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
