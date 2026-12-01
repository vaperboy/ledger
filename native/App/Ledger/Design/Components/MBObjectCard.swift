import SwiftUI

struct MBObjectGauge: Equatable {
    var value: Double
    var label: String
    var tone: MBRingGauge.Tone
}

struct MBObjectCard: View, Equatable {
    enum Phase: Equatable { case rest, needsService, servicing, disabled, loading }

    let picture: MBArtKey?
    var icon: MBIcon = .wrench
    let name: String
    let detail: String
    let gauge: MBObjectGauge?
    let statusText: String?
    let statusState: MBStatusPill.State?
    var phase: Phase = .rest
    var action: (() -> Void)? = nil

    static func == (a: MBObjectCard, b: MBObjectCard) -> Bool {
        a.picture == b.picture && a.icon == b.icon && a.name == b.name && a.detail == b.detail && a.gauge == b.gauge
            && a.statusText == b.statusText && a.statusState == b.statusState && a.phase == b.phase
    }

    var body: some View {
        if let action {
            Button(action: action) { card }.buttonStyle(MBPressStyle())
        } else {
            card
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            picturePart
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).mbText(.name, color: MB.ink).lineLimit(1)
                    Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: 0)
                if let gauge {
                    VStack(spacing: 2) {
                        MBRingGauge(value: gauge.value, label: gauge.label, tone: gauge.tone, size: .s44)
                        Text(gauge.label).mbText(.micro, color: MB.inkFaint).lineLimit(1)
                    }
                }
            }
            .padding(MB.Space.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(shape)
        .background(shape.fill(MB.cardFill))
        .overlay(shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
        .saturation(phase == .disabled ? 0 : 1)
        .opacity(phase == .disabled ? 0.5 : 1)
        .redacted(reason: phase == .loading ? .placeholder : [])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let ring: String? = gauge.map { $0.label + " " + String(Int(($0.value * 100).rounded())) + " percent" }
        return [name, detail, ring, statusText].compactMap { $0 }.joined(separator: ", ")
    }

    @ViewBuilder private var picturePart: some View {
        if let picture {
            MBPictureBand(art: picture, kind: "", status: statusText.map { (text: $0, state: statusState ?? .ok) }, height: 66)
        } else {
            HStack {
                MBIconView(icon, size: 22, color: MB.brass)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(MB.well))
                Spacer(minLength: 0)
                if let statusText { MBStatusPill(text: statusText, state: statusState ?? .ok) }
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.top, MB.Space.m)
        }
    }
}
