import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CompanyCentreLink: View {
    var cityID: String
    @Environment(GameStore.self) private var store

    var body: some View {
        Button("Rent a shop in a shopping centre") {
            let key = store.cityKey(cityID)
            store.push(.sharedBuild(.city(countryCode: key.countryCode, cityID: key.cityID)))
        }
        .buttonStyle(BuildButtonStyle(kind: .outline))
        .accessibilityIdentifier("company-centres")
    }
}

struct SharedBuildScreen: View {
    var route: SharedBuildRoute

    var body: some View {
        switch route {
        case .city(let country, let city): SharedCityPage(key: CityKey(countryCode: country, cityID: city))
        case .centre(let country, let city, let place): CentrePage(key: CityKey(countryCode: country, cityID: city), placeID: place)
        case .centreSetup(let country, let city, let place): CentreSetupPage(key: CityKey(countryCode: country, cityID: city), placeID: place)
        case .rentUnit(let country, let city, let place, let unit): CentreRentPage(key: CityKey(countryCode: country, cityID: city), placeID: place, unit: unit)
        case .ventureStart(let country, let city, let place): VentureStartPage(key: CityKey(countryCode: country, cityID: city), placeID: place)
        case .venture(let id): VenturePage(id: id)
        case .popup(let country, let city, let place): PopupPage(key: CityKey(countryCode: country, cityID: city), placeID: place)
        }
    }
}

struct SharedPage<Content: View>: View {
    var title: String
    var identifier: String
    var subtitle: String = ""
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            BuildHeader(title: title, subtitle: subtitle)
            MBScroll(lazy: false) {
                VStack(alignment: .leading, spacing: MB.Space.m) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buildPage()
        .accessibilityIdentifier(identifier)
    }
}

struct SharedBusy: View {
    var body: some View {
        MBLoadingDots(color: MB.brass)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .accessibilityLabel("Loading")
    }
}

struct SharedProblem: View {
    var why: String
    var retry: () -> Void

    var body: some View {
        VStack(spacing: MB.Space.s) {
            BuildNote(text: "Not available yet. \(why)")
            Button("Try again", action: retry)
                .buttonStyle(BuildButtonStyle(kind: .outline))
        }
        .accessibilityIdentifier("shared-unavailable")
    }
}

struct SharedHero: View {
    var trade: String?
    var progress: Double? = nil
    var height: CGFloat = 160

    private var art: ArtShape? {
        if let progress {
            let index = BuildingArtIndex.bundled
            return index.site(progress: progress).map { index.shape($0, side: 2) }
        }
        guard let trade, let composer = BuildingComposer.bundled, let firm = composer.set.trades[trade]?.firm else { return nil }
        return composer.firm(firm, side: 1)
    }

    var body: some View {
        if let art { BuildingPicture(art: art, height: height) }
    }
}

struct SharedFigures: View {
    var items: [(String, String)]

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            ForEach(Array(items.enumerated()), id: \.offset) { (_: Int, item: (String, String)) in
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.0).mbFace(19, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                    Text(item.1).mbFace(11, 600, MB.inkSoft).lineLimit(3).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct SharedRow<Trailing: View>: View {
    var title: String
    var detail: String
    var face: String? = nil
    var mine = false
    var trade: String? = nil
    var dashed = false
    @ViewBuilder var trailing: Trailing
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.s) {
            if dashed {
                Text("+").mbFace(20, 700, MB.inkSoft).frame(width: 40, height: 40)
                    .overlay(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).strokeBorder(palette.hair, style: StrokeStyle(lineWidth: MB.Stroke.rim, dash: [4, 3])))
                    .accessibilityHidden(true)
            } else if let face {
                PlayerFace(identity: PlayerIdentity(id: face, name: face, isYou: mine), size: 40).accessibilityHidden(true)
            } else if let trade {
                SharedTradeArt(trade: trade)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).mbFace(14, 700, MB.ink).lineLimit(2)
                Text(detail).mbFace(12, 500, MB.inkSoft).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            trailing
        }
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
    }
}

struct SharedTradeArt: View {
    var trade: String
    var side: CGFloat = 40

    var body: some View {
        MBArt(EmpireArt.trade(trade), contentMode: .fit)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct SharedPill: View {
    var title: String
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(BuildButtonStyle())
            .frame(width: 92)
            .accessibilityIdentifier(identifier)
    }
}

extension GameStore {
    func sharedCurrency() -> Currency? { engine?.homeCurrency }
}
