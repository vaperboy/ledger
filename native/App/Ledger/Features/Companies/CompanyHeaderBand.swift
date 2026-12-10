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
        .contentShape(shape)
        .overlay(shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair).accessibilityHidden(true))
        .animation(MBMotion.fade, value: header.statusText)
        .animation(MBMotion.dim, value: header.lightsOff)
    }

    private var picture: some View {
        ZStack {
            MB.ground
            art
                .saturation(header.lightsOff ? 0 : 0.9)
                .brightness(header.lightsOff ? -0.45 : -0.3)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: MB.ink, location: 1)], startPoint: .leading, endPoint: .trailing))
                .accessibilityHidden(true)
            LinearGradient(stops: [.init(color: MB.pictureShade, location: 0), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                .accessibilityHidden(true)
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
