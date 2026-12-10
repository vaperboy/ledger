import SwiftUI
import Simulation

struct CompanyHeaderBand: View, Equatable {
    let header: CompanyHeaderSummary

    static func == (a: CompanyHeaderBand, b: CompanyHeaderBand) -> Bool { a.header == b.header }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        HStack(alignment: .center, spacing: MB.Space.m) {
            MBCrestWell(art: header.crest, size: .s44, label: header.name)
                .opacity(header.lightsOff ? 0.7 : 1)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                HStack(spacing: MB.Space.xxs) {
                    MBIconView(MBArea.company.icon, size: 11, color: MBArea.company.accent.color)
                    Text(MBArea.company.title.uppercased()).mbText(.overline, color: MBArea.company.accent.color).lineLimit(1)
                }
                .accessibilityHidden(true)
                Text(header.name)
                    .mbText(.screenTitle, color: MB.inkBright)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .mbTravelTarget(id: "name-" + header.routeKey)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityValue("In " + MBArea.company.title)
                    .accessibilityIdentifier("area-" + MBArea.company.rawValue)
                Text(header.kindLine).mbText(.caption, color: MB.ink).lineLimit(1)
                if !header.context.isEmpty {
                    Text(header.context).mbText(.micro, color: MB.inkSoft).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MBStatusPill(text: header.statusText, state: header.status, overPicture: true)
                .fixedSize()
                .accessibilityIdentifier("company-status")
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background { Color.clear.overlay { picture }.allowsHitTesting(false).accessibilityHidden(true) }
        .clipShape(shape)
        .overlay { rim }
        .animation(MBMotion.fade, value: header.statusText)
        .animation(MBMotion.dim, value: header.lightsOff)
    }

    private var rim: some View {
        StaticCanvas(key: "band-rim") { (ctx: inout GraphicsContext, size: CGSize) in
            let path = Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: MB.Stroke.hair / 2, dy: MB.Stroke.hair / 2),
                            cornerRadius: MB.Radius.card, style: .continuous)
            ctx.stroke(path, with: .color(MB.cardHair), lineWidth: MB.Stroke.hair)
        }
        .allowsHitTesting(false)
    }

    private var picture: some View {
        let dim: Double = header.lightsOff ? 0.45 : 0.3
        return ZStack {
            StaticCanvas(key: "band-ground") { (ctx: inout GraphicsContext, size: CGSize) in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(MB.ground))
            }
            art
            StaticCanvas(key: "band-shade-\(dim)") { (ctx: inout GraphicsContext, size: CGSize) in
                let rect = Path(CGRect(origin: .zero, size: size))
                let end = CGPoint(x: size.width, y: 0)
                ctx.fill(rect, with: .color(MB.shadowInk.opacity(dim)))
                ctx.fill(rect, with: .linearGradient(Gradient(stops: [.init(color: MB.ground, location: 0.2), .init(color: MB.ground.opacity(0), location: 1)]), startPoint: .zero, endPoint: end))
                ctx.fill(rect, with: .linearGradient(Gradient(stops: [.init(color: MB.pictureShade, location: 0), .init(color: .clear, location: 1)]), startPoint: .zero, endPoint: end))
            }
        }
    }

    @ViewBuilder private var art: some View {
        if let banner = LookKit.item(header.bannerID) {
            BackdropStill(reward: banner, scrim: 0)
        } else {
            ArtPicture(source: MBArt.source(header.picture), size: CGSize(width: 400, height: 240))
        }
    }
}
