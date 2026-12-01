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
    var lift: MBLift = .card
    var action: (() -> Void)? = nil

    static func == (a: MBObjectCard, b: MBObjectCard) -> Bool {
        a.picture == b.picture && a.icon == b.icon && a.name == b.name && a.detail == b.detail && a.gauge == b.gauge
            && a.statusText == b.statusText && a.statusState == b.statusState && a.phase == b.phase && a.lift == b.lift
    }

    var body: some View {
        if phase == .loading {
            MBSkeletonCard(kind: .half)
        } else if let action {
            Button(action: action) { card }
                .buttonStyle(MBPressStyle())
                .accessibilityAddTraits(.isButton)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            band.frame(height: 66).frame(maxWidth: .infinity).clipped()
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(name).mbText(.name).lineLimit(1)
                    Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let gauge {
                    VStack(spacing: MB.Space.xxs) {
                        MBRingGauge(value: gauge.value, label: gauge.label, tone: gauge.tone, size: .s44)
                        Text(gauge.label).mbText(.micro, color: MB.inkFaint).lineLimit(1)
                    }
                }
            }
            .padding(MB.Space.s)
            Spacer(minLength: 0)
        }
        .frame(height: 140)
        .overlay(alignment: .topTrailing) {
            if let statusText {
                MBStatusPill(text: statusText, state: statusState ?? .ok, overPicture: picture != nil).padding(MB.Space.s)
            }
        }
        .mbCard(lift: lift)
        .opacity(phase == .disabled ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder private var band: some View {
        if let picture {
            MBArt(picture)
        } else {
            ZStack {
                Color.clear
                MBIconView(icon, size: 22, color: MB.brass)
                    .frame(width: 44, height: 44)
                    .mbWell(radius: 22)
            }
        }
    }

    private var spoken: String {
        var parts: [String] = [name]
        if let gauge { parts.append("\(gauge.label) \(Int((min(max(gauge.value, 0), 1) * 100).rounded())) percent") }
        if let statusText { parts.append(statusText) }
        return parts.joined(separator: ", ")
    }
}
