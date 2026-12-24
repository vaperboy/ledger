import SwiftUI
import GameCore

struct CompanyCrest: View {
    enum Size: CGFloat {
        case s44 = 40, s78 = 64
    }

    static let photoTrades: Set<String> = [
        "trade.acctfirm", "trade.airline", "trade.cafe", "trade.carclean", "trade.casino", "trade.dental",
        "trade.fund", "trade.gamestudio", "trade.kiosk", "trade.law", "trade.nightclub", "trade.oilgas",
        "trade.pets", "trade.power", "trade.resrent", "trade.taxi", "trade.webdev", "trade.wh3pl",
    ]

    static let plateHex: UInt32 = 0xFFFDF8

    static func platesLight(hasPicture: Bool) -> Bool { hasPicture }

    let art: MBArtKey?
    var mark: EmblemSpec? = nil
    let size: Size
    let label: String

    private var diameter: CGFloat { size.rawValue }

    private var tradeName: String? {
        if case .file(let name)? = art, name.hasPrefix("trade.") { return name }
        return nil
    }

    private var isPhoto: Bool { tradeName.map { Self.photoTrades.contains($0) } ?? false }

    var body: some View {
        Group {
            if let mark {
                emblem(mark)
            } else {
                well
            }
        }
        .padding(2)
        .background(Circle().fill(MBInk(MB.ground).opacity(0.8)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }

    private var well: some View {
        ZStack {
            Circle().fill(Self.platesLight(hasPicture: hasPicture) ? Color(hex: Self.plateHex) : MB.portraitWell)
            picture
            Circle().strokeBorder(MBInk(MB.brass), lineWidth: MB.Stroke.rim)
        }
        .frame(width: diameter, height: diameter)
    }

    private func emblem(_ spec: EmblemSpec) -> some View {
        var round: EmblemSpec = spec
        round.shape = .round
        return EmblemView(spec: round, size: diameter)
            .overlay(Circle().strokeBorder(MBInk(MB.brass), lineWidth: MB.Stroke.rim))
    }

    private var hasPicture: Bool { art.flatMap { (key: MBArtKey) -> ArtSource? in MBArt.source(key) } != nil }

    private var inner: CGFloat { diameter * (isPhoto ? 0.88 : 0.74) }

    @ViewBuilder
    private var picture: some View {
        if let source = art.flatMap({ (key: MBArtKey) -> ArtSource? in MBArt.source(key) }) {
            ArtLoaded(source: source, size: CGSize(width: inner, height: inner)) { (phase: ArtPhase) in
                switch phase {
                case .image(let image): styled(image)
                case .loading: Color.clear.frame(width: inner, height: inner)
                case .missing: initials
                }
            }
        } else {
            initials
        }
    }

    @ViewBuilder
    private func styled(_ image: Image) -> some View {
        let graded = tradeName != nil
        if isPhoto {
            image
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(width: inner, height: inner)
                .clipShape(Circle())
                .saturation(0.85)
                .colorMultiply(Color(hex: 0xFFF1DC))
        } else {
            image
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: inner, height: inner)
                .saturation(graded ? 0.85 : 1)
                .colorMultiply(graded ? Color(hex: 0xFFF1DC) : .white)
        }
    }

    @ViewBuilder
    private var initials: some View {
        let letters = ArtLibrary.initials(label)
        if letters.isEmpty {
            MBIconView(.crest, size: diameter * 0.5, color: MB.brass)
        } else {
            Text(letters)
                .mbText(size == .s78 ? .cardFigure : .name, color: MB.brass)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: diameter * 0.74, height: diameter * 0.74)
        }
    }
}
