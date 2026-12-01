import SwiftUI

struct MBObjectGauge {
    var value: Double
    var label: String
    var tone: MBRingGauge.Tone = .brass
}

struct MBObjectStatus {
    var text: String
    var state: MBStatusPill.State
}

struct MBObjectCard: View {
    var picture: MBArtKey?
    var icon: MBIcon
    let name: String
    var detail: String = ""
    var gauge: MBObjectGauge?
    var status: MBObjectStatus?
    var action: (() -> Void)? = nil

    var body: some View {
        Group {
            if let action {
                Button(action: action) { card }.buttonStyle(.plain)
            } else {
                card
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top) {
                visual
                Spacer(minLength: MB.Space.s)
                if let status { MBStatusPill(text: status.text, state: status.state) }
            }
            Text(name).mbText(.name, color: MB.ink).lineLimit(2)
            HStack(alignment: .bottom) {
                Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(3)
                Spacer(minLength: MB.Space.s)
                if let gauge {
                    VStack(spacing: 2) {
                        MBRingGauge(value: gauge.value, label: gauge.label, tone: gauge.tone, size: .s44)
                        Text(gauge.label).mbText(.caption, color: MB.inkFaint)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    @ViewBuilder private var visual: some View {
        if let picture {
            MBArt(picture, contentMode: .fill)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well))
        } else {
            MBIconView(icon, size: 22, color: MB.brass)
                .frame(width: 44, height: 44)
                .mbWell(radius: 22)
        }
    }
}
