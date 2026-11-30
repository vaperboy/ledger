import SwiftUI

/// A company or rival crest in a dark round well with a brass rim.
struct MBCrestWell: View {
    enum Size: CGFloat {
        case s = 44, l = 78
    }

    /// Trade pictures that are square photographs, not crests; they fill the well instead of sitting inside it.
    static let photoTrades: Set<String> = [
        "trade.acctfirm", "trade.airline", "trade.cafe", "trade.carclean", "trade.casino", "trade.dental",
        "trade.fund", "trade.gamestudio", "trade.kiosk", "trade.law", "trade.nightclub", "trade.oilgas",
        "trade.pets", "trade.power", "trade.resrent", "trade.startup", "trade.taxi", "trade.webdev", "trade.wh3pl",
    ]

    let art: MBArtKey?
    let size: Size
    let label: String

    private var diameter: CGFloat { size.rawValue }

    private var tradeName: String? {
        if case .file(let name)? = art, name.hasPrefix("trade.") { return name }
        return nil
    }

    private var isPhoto: Bool { tradeName.map { Self.photoTrades.contains($0) } ?? false }

    var body: some View {
        ZStack {
            Circle().fill(MB.portraitWell)
            picture
            Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim)
        }
        .frame(width: diameter, height: diameter)
        .padding(3)
        .background(Circle().fill(MB.ground.opacity(0.8)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }

    @ViewBuilder
    private var picture: some View {
        if let art {
            let graded = tradeName != nil
            if isPhoto {
                MBArt(art, contentMode: .fill)
                    .frame(width: diameter * 0.88, height: diameter * 0.88)
                    .clipShape(Circle())
                    .saturation(0.85)
                    .colorMultiply(Color(hex: 0xFFF1DC))
            } else {
                MBArt(art, contentMode: .fit)
                    .frame(width: diameter * 0.74, height: diameter * 0.74)
                    .saturation(graded ? 0.85 : 1)
                    .colorMultiply(graded ? Color(hex: 0xFFF1DC) : .white)
            }
        } else {
            MBIconView(.crest, size: diameter * 0.44, color: MB.brass.opacity(0.5))
        }
    }
}
