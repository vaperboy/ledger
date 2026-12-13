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

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown: Double = 0
    @State private var settled = false

    static func == (lhs: MBObjectCard, rhs: MBObjectCard) -> Bool {
        lhs.picture == rhs.picture && lhs.icon == rhs.icon && lhs.name == rhs.name && lhs.detail == rhs.detail
            && lhs.gauge == rhs.gauge && lhs.statusText == rhs.statusText && lhs.statusState == rhs.statusState
            && lhs.phase == rhs.phase && lhs.lift == rhs.lift
    }

    var body: some View {
        if phase == .loading {
            MBSkeletonCard(kind: .half)
        } else if let action {
            Button(action: action) { card }
                .buttonStyle(MBPressStyle())
                .disabled(phase == .disabled)
        } else {
            card
        }
    }

    private var percent: Int { Int(((gauge?.value ?? 0) * 100).rounded()) }

    private var card: some View {
        VStack(spacing: 0) {
            if let picture {
                MBPictureBand(art: picture, kind: "", status: nil, height: 66)
            } else {
                MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(MB.well))
                    .frame(maxWidth: .infinity, minHeight: 66)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(name).mbText(.name).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                    Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let gauge {
                    HStack(spacing: MB.Space.s) {
                        MBRingGauge(value: shown, label: gauge.label, tone: gauge.tone, size: .s28)
                        Text("\(gauge.label) \(percent)%").mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
            .padding(.horizontal, MB.Space.m)
            .padding(.top, MB.Space.s)
            .padding(.bottom, MB.Space.m)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .mbCard(lift: lift)
        .overlay(alignment: .topTrailing) {
            if let statusText, let statusState {
                MBStatusPill(text: statusText, state: statusState, overPicture: picture != nil)
                    .padding(9)
                    .animation(MBMotion.fade, value: statusText)
            }
        }
        .opacity(phase == .disabled ? 0.5 : 1)
        .onAppear { appear() }
        .onChange(of: gauge?.value) { _, new in
            if phase != .servicing { shown = new ?? 0 }
        }
        .onChange(of: phase) { _, new in
            if new == .servicing { service() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(gauge.map { "\($0.label) \(percent) percent" } ?? detail), \(statusText ?? "")")
    }

    private func appear() {
        guard !settled else { return }
        settled = true
        shown = gauge?.value ?? 0
        if phase == .servicing { service() }
    }

    private func service() {
        withAnimation(reduceMotion ? MBMotion.fade : MBMotion.gauge) {
            shown = 1
        } completion: {
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
        }
    }
}
