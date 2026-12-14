import SwiftUI

struct RarityFrame: View {
    var rarity: MBRarity
    var radius: CGFloat

    @Environment(\.mbAmbient) private var ambient

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }

    var body: some View {
        Group {
            switch rarity {
            case .common:
                shape.strokeBorder(rarity.color.opacity(0.75), lineWidth: 1)
            case .rare:
                ZStack {
                    shape.strokeBorder(rarity.vivid, lineWidth: 1.5)
                    RoundedRectangle(cornerRadius: max(0, radius - 3), style: .continuous)
                        .strokeBorder(rarity.vivid.opacity(0.35), lineWidth: 0.75)
                        .padding(3)
                }
                .mbGlow(rarity.vivid.opacity(0.35), radius: 6)
            case .epic:
                ZStack {
                    shape.strokeBorder(AngularGradient(colors: Self.epicStops, center: .center), lineWidth: 2)
                    RoundedRectangle(cornerRadius: max(0, radius - 4), style: .continuous)
                        .strokeBorder(rarity.vivid.opacity(0.3), lineWidth: 0.75)
                        .padding(4)
                }
                .mbGlow(rarity.vivid.opacity(0.5), radius: 10)
            case .legendary:
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !ambient.isRunning)) { (ctx: TimelineViewDefaultContext) in
                    let turn: Double = ambient.isRunning ? ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) / 6 : 0
                    ZStack {
                        shape.strokeBorder(AngularGradient(colors: Self.legendStops, center: .center, angle: .degrees(360 * turn)), lineWidth: 2.5)
                        RoundedRectangle(cornerRadius: max(0, radius - 5), style: .continuous)
                            .strokeBorder(Color(hex: 0xFFE2A8).opacity(0.4), lineWidth: 0.75)
                            .padding(5)
                    }
                }
                .mbGlow(rarity.vivid.opacity(0.6), radius: 14)
                .mbSheen(cornerRadius: radius, period: 3.2)
            case .mythic:
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !ambient.isRunning)) { (ctx: TimelineViewDefaultContext) in
                    let turn: Double = ambient.isRunning ? ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) / 5 : 0
                    ZStack {
                        shape.strokeBorder(AngularGradient(colors: Self.mythicStops, center: .center, angle: .degrees(360 * turn)), lineWidth: 2.5)
                        RoundedRectangle(cornerRadius: max(0, radius - 5), style: .continuous)
                            .strokeBorder(Color(hex: 0xBFF5F0).opacity(0.4), lineWidth: 0.75)
                            .padding(5)
                    }
                }
                .mbGlow(rarity.vivid.opacity(0.65), radius: 16)
                .mbSheen(cornerRadius: radius, period: 2.8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static let epicStops: [Color] = [Color(hex: 0xA855FF), Color(hex: 0xF06CFF), Color(hex: 0x7B3CFF), Color(hex: 0xD58BFF), Color(hex: 0xA855FF)]
    static let mythicStops: [Color] = [Color(hex: 0x45D0CC), Color(hex: 0x8F63FF), Color(hex: 0xBFF5F0), Color(hex: 0x5B3FD0), Color(hex: 0x45D0CC)]
    static let legendStops: [Color] = [Color(hex: 0xFFD27A), Color(hex: 0xFF8A1F), Color(hex: 0xFFF1C9), Color(hex: 0xE0631A), Color(hex: 0xFFD27A)]
}

struct RarityTag: View {
    var rarity: MBRarity

    var body: some View {
        Text(rarity.title.uppercased())
            .mbText(.pill, color: rarity.ink)
            .padding(.horizontal, MB.Space.s)
            .frame(height: 20)
            .background {
                Capsule().fill(rarity == .mythic ? AnyShapeStyle(LinearGradient(colors: [rarity.color, rarity.vivid], startPoint: .leading, endPoint: .trailing)) : rarity == .legendary ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFD27A), Color(hex: 0xFF8A1F)], startPoint: .leading, endPoint: .trailing))
                                                    : AnyShapeStyle(rarity == .common ? rarity.color : rarity.vivid))
            }
            .fixedSize()
            .accessibilityLabel(rarity.title)
    }
}

extension View {
    func mbRarityFrame(_ rarity: MBRarity?, radius: CGFloat = MB.Radius.card) -> some View {
        overlay { if let rarity { RarityFrame(rarity: rarity, radius: radius) } }
    }
}
