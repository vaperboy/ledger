import SwiftUI

struct MBObjectGauge {
    var value: Double
    var label: String
    var tone: MBRingGauge.Tone = .brass
}

enum MBObjectPhase {
    case rest, needsService, servicing
}

struct MBObjectCard: View {
    let picture: MBArtKey?
    var icon: MBIcon = .crest
    let name: String
    var detail: String = ""
    var gauge: MBObjectGauge? = nil
    var status: (text: String, state: MBStatusPill.State)? = nil
    var phase: MBObjectPhase = .rest
    var lift: MBLift = .card
    var identifier: String = ""
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                art
                HStack(alignment: .bottom, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).mbText(.name, color: MB.ink).lineLimit(2).multilineTextAlignment(.leading)
                        if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(2).multilineTextAlignment(.leading) }
                    }
                    Spacer(minLength: 0)
                    if let gauge {
                        VStack(spacing: 2) {
                            MBRingGauge(value: phase == .servicing ? 1 : gauge.value, label: gauge.label, tone: gauge.tone, size: .s28)
                            Text(gauge.label).mbText(.micro, color: MB.inkFaint).lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: lift)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
        .modifier(MBObjectIdentifier(identifier: identifier))
    }

    private var art: some View {
        Color.clear
            .frame(height: 74)
            .overlay {
                if let picture {
                    MBArt(picture, contentMode: .fill)
                } else {
                    MBIconView(icon, size: 22, color: MB.inkSoft).frame(width: 44, height: 44).mbWell(radius: 22)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if let status { MBStatusPill(text: status.text, state: status.state, overPicture: true).padding(MB.Space.s) }
            }
    }

    private var accessibilityText: String {
        var parts: [String] = [name]
        if let gauge { parts.append("\(gauge.label.lowercased()) \(Int((min(max(gauge.value, 0), 1) * 100).rounded())) percent") }
        if let status { parts.append(status.text.lowercased()) }
        return parts.joined(separator: ", ")
    }
}

private struct MBObjectIdentifier: ViewModifier {
    var identifier: String

    func body(content: Content) -> some View {
        if identifier.isEmpty { content } else { content.accessibilityIdentifier(identifier) }
    }
}
