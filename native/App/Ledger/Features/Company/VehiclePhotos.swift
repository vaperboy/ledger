import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum VehiclePhotos {
    static func style(family: String) -> CarStyle {
        switch family {
        case "coupe": return .sports
        case "family": return .family
        case "hatch", "small": return .hatchback
        case "sedan": return .saloon
        case "suv": return .suv
        case "truck": return .pickup
        case "estate": return .estate
        default:
            let van: Bool = ["van", "bus", "truck", "ambulance"].contains { (word: String) -> Bool in family.contains(word) } || family == "taxi_xl"
            return GameEngine.carStyle(family, kind: van ? "van" : "car")
        }
    }

    static func car(family: String) -> MBArtKey { .file(HomeArt.carKey(style(family: family), angle: .sw)) }
}

enum CompanyPictures {
    static func premises(_ e: GameEngine, _ co: Company) -> MBArtKey {
        let trade = e.tradeInfo(companyID: co.id)
        let place = e.state.premises(of: co)
        return TradeArt.hero(tradeID: co.type, premisesKind: place.kind ?? trade?.premisesKind,
                             squareMetres: place.squareMetres > 0 ? place.squareMetres : (trade?.premisesM2 ?? 0), companyID: co.id)
    }
}

struct PagePicture: View {
    var art: MBArtKey
    var height: CGFloat = 190
    var fits = false

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                MBArt(art, contentMode: fits ? .fit : .fill)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .clipped()
            .padding(.horizontal, -MB.Space.page)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct PictureRow: View {
    var art: MBArtKey
    var title: String
    var subtitle: String
    var value: String
    var note: String = ""
    var tint: Color = MB.ink
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: MB.Space.m) {
            MBArt(art, contentMode: .fit)
                .frame(width: 60, height: MB.Space.touch)
                .accessibilityHidden(true)
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    words
                    figures(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                words
                Spacer(minLength: MB.Space.s)
                figures(.trailing)
            }
        }
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.name, color: MB.ink).lineLimit(type.isAccessibilitySize ? nil : 2)
            if !subtitle.isEmpty { Text(subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(type.isAccessibilitySize ? nil : 2) }
        }
    }

    private func figures(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: MB.Space.xxs) {
            Text(value).mbText(.rowFigure, color: tint).lineLimit(1).minimumScaleFactor(0.7)
            if !note.isEmpty { Text(note).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7) }
        }
    }
}

struct FactBox: View {
    var items: [MBFigureItem]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        layout {
            ForEach(items) { (it: MBFigureItem) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(it.value).mbText(.bigFigure, color: it.tint).lineLimit(1).minimumScaleFactor(0.6)
                    Text(it.label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
