import SwiftUI

struct MBObjectGauge: Equatable {
    var value: Double
    var label: String
    var tone: MBRingGauge.Tone
}

/// A machine, vehicle, property or stock line: its picture, name, detail, an optional gauge and a status.
struct MBObjectCard: View {
    let picture: MBArtKey?
    let icon: MBIcon
    let name: String
    let detail: String
    var extra: (text: String, tint: Color)? = nil
    var gauge: MBObjectGauge? = nil
    var status: (text: String, state: MBStatusPill.State)? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                if let picture {
                    MBPictureBand(art: picture, kind: "", status: status, height: 84)
                        .padding(.horizontal, -MB.Space.l)
                        .padding(.top, -MB.Space.l)
                        .padding(.bottom, MB.Space.m)
                } else {
                    iconBand
                }
                HStack(alignment: .bottom, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(name).mbText(.name, color: MB.ink).lineLimit(2)
                        Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                        if let extra {
                            Text(extra.text).mbText(.caption, color: extra.tint).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if let gauge {
                        MBRingGauge(value: gauge.value, label: gauge.label, tone: gauge.tone, size: .s28)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel([name, detail, extra?.text, status?.text].compactMap { $0 }.joined(separator: ", "))
    }

    private var iconBand: some View {
        HStack {
            ZStack {
                Circle().fill(MB.well).frame(width: 44, height: 44)
                MBIconView(icon, size: 20, color: MB.brass)
            }
            Spacer(minLength: 0)
            if let status { MBStatusPill(text: status.text, state: status.state) }
        }
        .padding(.bottom, MB.Space.m)
    }
}
