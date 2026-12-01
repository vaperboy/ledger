import SwiftUI

struct MBObjectGauge {
    var value: Double
    var label: String
    var tone: MBRingGauge.Tone
}

struct MBObjectCard: View {
    var picture: MBArtKey?
    var icon: MBIcon = .building
    var name: String
    var detail: String
    var gauge: MBObjectGauge? = nil
    var status: (text: String, state: MBStatusPill.State)? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                band
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(name).mbText(.name, color: MB.ink).lineLimit(2)
                    Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, MB.Space.m)
                if let gauge {
                    HStack {
                        Spacer(minLength: 0)
                        VStack(spacing: MB.Space.xxs) {
                            MBRingGauge(value: gauge.value, label: gauge.label, tone: gauge.tone, size: .s44)
                            Text(gauge.label).mbText(.micro, color: MB.inkFaint)
                        }
                    }
                    .padding(.horizontal, MB.Space.m)
                }
            }
            .padding(.bottom, MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var band: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let picture {
                    MBArt(picture)
                } else {
                    MBIconView(icon, size: 22, color: MB.brass)
                        .frame(width: 44, height: 44)
                        .mbWell(radius: 22)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 96)
            .clipped()
            if let status {
                MBStatusPill(text: status.text, state: status.state, overPicture: picture != nil)
                    .padding(MB.Space.s)
            }
        }
    }
}
