import SwiftUI
import GameCore
import Businesses
import Property
import Simulation

struct PlotFigure: Identifiable {
    var value: String
    var label: String
    var id: String { label }
}

struct PlotFigures: View {
    var figures: [PlotFigure]

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            ForEach(figures) { (figure: PlotFigure) in
                VStack(alignment: .leading, spacing: 0) {
                    Text(figure.value).mbFace(18, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                    Text(figure.label).mbFace(12, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct PlotBanner: View {
    var placeID: String
    var squareMetres: Double
    var pieces: [PremisesLookItem]
    var narrow: Bool
    var logoCompany: Company? = nil
    var height: CGFloat = 260

    var body: some View {
        PlotPicture(polygon: PlotArt.polygon(id: placeID, squareMetres: squareMetres, narrow: narrow), pieces: pieces,
                    seed: placeID, logoCompany: logoCompany, height: height)
            .frame(maxWidth: .infinity)
    }
}

enum PlotWords {
    static func passing(footfall: Int, reasons: [CityReason]) -> String {
        if reasons.contains(where: { $0.text == "Busy street" }) { return "Busy" }
        if reasons.contains(where: { $0.text == "Few people pass by" }) { return "Quiet" }
        return footfall > 0 ? "Steady" : ""
    }

    static func meaning(_ reason: CityReason, passing: Int) -> String {
        switch reason.text {
        case "Quiet and clean": return "Good for homes and caf\u{00E9}s"
        case "Steady passing trade", "Busy street", "Few people pass by": return "\(passing.formatted()) people walk past each day"
        case "No parking", "No car park nearby": return "People who drive may go somewhere else"
        case "Parking close by": return "People who drive can stop here"
        case "Noisy street", "Factory smoke nearby", "Next to a nightclub": return "Bad for homes and caf\u{00E9}s"
        case "Park close by": return "People like to live and eat near it"
        case "Can flood here": return "Water can damage a building here"
        case "Break-ins are common": return "Protect it, or expect losses"
        case "Cheap for this city", "Usual price for this city", "Expensive for this city": return "Compared with other land in the city"
        default: return reason.good ? "Good for a building here" : "Bad for a building here"
        }
    }

    static func street(_ address: String) -> String {
        address.split(separator: " ").filter { (word: Substring) -> Bool in word.first?.isNumber != true }.joined(separator: " ")
    }
}

struct CityLandCard: View {
    var place: CityPlaceRead
    var close: () -> Void
    var seePrice: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            PlotBanner(placeID: place.id, squareMetres: Double(place.place.landM2),
                       pieces: store.engine?.plotDressing(placeID: place.id, area: place.place.area) ?? [],
                       narrow: place.place.area == .oldTown)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("City land, \(PlotWords.street(place.place.address))").mbFace(22, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
                Text("The city keeps it. Small green in the centre, meadow at the edge of town.")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            PlotFigures(figures: [PlotFigure(value: "City", label: "Owner"), PlotFigure(value: place.place.area.name(), label: "Area"),
                                  PlotFigure(value: "\(place.place.landM2) m\u{00B2}", label: "Size")])
            HStack(spacing: MB.Space.s) {
                Button("Close", action: close)
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("city-land-close")
                Button("See price", action: seePrice)
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("city-buy")
            }
        }
    }
}
