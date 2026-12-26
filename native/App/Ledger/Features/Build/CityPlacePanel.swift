import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import LateGame
import Simulation

struct CityPlacePanel: View {
    var summary: CityMapSummary
    var place: CityPlaceRead
    var choose: ((CityPlaceChoice) -> Void)?
    var show: ((String) -> Void)? = nil
    var close: () -> Void
    @Environment(GameStore.self) private var store

    private func open() {
        store.push(.cityPlace(countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "", placeID: place.id))
    }

    var body: some View {
        Group {
            if choose == nil, let read = summary.read {
                SharedPlacePanel(key: CityKey(countryCode: read.countryCode, cityID: read.cityID), place: place, currency: summary.currency, close: close, showsExtras: false) {
                    CityPlaceCard(summary: summary, place: place, close: close)
                }
            } else {
                standard
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-place")
    }

    private func held(_ name: String) -> String { "panel.\(name).\(place.id).\(CityShared.shared.revision)" }

    private var standard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            title
            surroundings
            holderSafety(place)
            chooser
            if place.status == .free, place.place.floorM2 > 0 { CityStaffingCard(placeID: place.id, town: summary.read?.cityName ?? "", select: show) }
        }
    }

    @ViewBuilder private var surroundings: some View {
        if let read = summary.read, place.status == .taken { CityPlaceStory(read: read, place: place, currency: summary.currency) }
        if let read = summary.read {
            if let noise = store.memo(held("noise"), { $0.cityNoise(place.id, in: read) }) ?? nil {
                CityNoiseRows(note: noise)
            } else {
                CityReasonList(reasons: Array(store.cityWhy(read, placeID: place.id).prefix(3)))
            }
        }
    }

    @ViewBuilder private func holderSafety(_ place: CityPlaceRead) -> some View {
        if let holder = place.holder, !holder.mine {
            AuthorSafetyButton(author: ContentAuthor(kind: .place, ref: place.id, name: holder.name))
        }
    }

    private var title: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(place.place.address).mbFace(20, 800, MB.ink, .title).lineLimit(2).minimumScaleFactor(0.8)
                Text(CityPlaceWords.state(place)).mbFace(15, 600, place.status == .mine ? MB.gain : MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(CityPlaceWords.cardLine(place, currency: summary.currency)).mbFace(12, 500, MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if place.place.starter && place.status != .taken {
                    Text(CityPlaceWords.reserved).mbFace(12, 700, MB.brass).lineLimit(2).accessibilityIdentifier("city-reserved")
                }
            }
            Spacer(minLength: MB.Space.s)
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

    @ViewBuilder private var chooser: some View {
        if place.status == .free {
            if let why = store.engine.flatMap({ CityPlaceWords.reservedRefusal($0, place) }) { BuildNote(text: why) }
            Button("Choose this place") {
                choose?(CityPlaceChoice(placeID: place.id, countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "",
                                        address: place.place.address, monthlyRent: place.monthlyRent, price: place.price))
            }
            .buttonStyle(BuildButtonStyle())
            .coachAnchor(.mapChoose)
            .disabled(store.engine.flatMap { CityPlaceWords.reservedRefusal($0, place) } != nil)
            .accessibilityIdentifier("city-choose")
        } else {
            BuildNote(text: "This place is taken. Pick a free one.")
        }
    }
}
