import SwiftUI
import UIKit

/// Hold to confirm: a capsule that fills while the finger stays down and acts only when the fill is full.
struct MBHoldButton: View {
    enum Tone { case gold, danger }

    let title: String
    let doneTitle: String
    var tone: Tone = .gold
    var duration: Double = 1.1
    let action: () -> Void

    @State private var progress: Double = 0
    @State private var holding = false
    @State private var landed = false
    @State private var scale: CGFloat = 1
    @State private var assistive = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    @State private var askingToConfirm = false
    @Environment(\.isEnabled) private var isEnabled

    init(title: String, doneTitle: String, tone: Tone = .gold, duration: Double = 1.1, action: @escaping () -> Void) {
        self.title = title
        self.doneTitle = doneTitle
        self.tone = tone
        self.duration = duration
        self.action = action
    }

    private var colour: Color { tone == .gold ? MB.brass : MB.loss }
    private var ringColour: Color { tone == .gold ? MB.brassHi : MB.loss }

    var body: some View {
        Group {
            if assistive {
                Button { askingToConfirm = true } label: { face }
                    .buttonStyle(.plain)
                    .accessibilityLabel(title)
                    .accessibilityHint("Double tap to confirm")
                    .alert(title, isPresented: $askingToConfirm) {
                        Button("Confirm") { action() }
                        Button("Cancel", role: .cancel) {}
                    }
            } else {
                face
                    .gesture(holdGesture)
                    .simultaneousGesture(releaseGesture)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isButton)
            }
        }
        .opacity(isEnabled ? 1 : 0.4)
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in refreshAssistive() }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.switchControlStatusDidChangeNotification)) { _ in refreshAssistive() }
    }

    private var face: some View {
        let shape = Capsule()
        return HStack(spacing: MB.Space.s) {
            Text(landed ? doneTitle : title)
                .mbText(.buttonL, color: colour)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            ring
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, minHeight: MBButtonSize.large.height)
        .background {
            ZStack(alignment: .leading) {
                shape.fill(tone == .gold ? MB.buttonTint : MB.loss.opacity(0.06))
                GeometryReader { geo in
                    Rectangle()
                        .fill(colour.opacity(0.24))
                        .frame(width: geo.size.width * progress)
                }
                .clipShape(shape)
            }
        }
        .overlay(shape.strokeBorder(colour, lineWidth: 1.5).allowsHitTesting(false))
        .scaleEffect(scale)
        .contentShape(shape)
    }

    private var ring: some View {
        ZStack {
            Circle().inset(by: MB.Stroke.gauge / 2).stroke(MB.hair, lineWidth: MB.Stroke.gauge)
            Circle().inset(by: MB.Stroke.gauge / 2)
                .trim(from: 0, to: progress)
                .stroke(ringColour, style: StrokeStyle(lineWidth: MB.Stroke.gauge, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }

    private var holdGesture: some Gesture {
        LongPressGesture(minimumDuration: duration, maximumDistance: 40)
            .onChanged { pressing in if pressing { begin() } }
            .onEnded { _ in land() }
    }

    /// Lifting the finger before the hold has landed cancels it.
    private var releaseGesture: some Gesture {
        DragGesture(minimumDistance: 0).onEnded { _ in
            if landed && !holding { return }
            if holding { cancel() }
        }
    }

    private func begin() {
        guard isEnabled, !holding else { return }
        holding = true
        landed = false
        withAnimation(MBMotion.pressDown) { scale = 0.98 }
        withAnimation(.linear(duration: duration)) { progress = 1 }
        MBHaptics.startHold(duration: duration)
        MBSound.play(.holdRise)
    }

    private func land() {
        guard holding else { return }
        holding = false
        landed = true
        progress = 1
        MBSound.stop(.holdRise)
        MBHaptics.stopHold(landed: true)
        MBSound.play(.stamp)
        scale = 0.96
        withAnimation(MBMotion.reward) { scale = 1 }
        action()
        // The button stays usable if the screen does not leave: the fill and label return after a moment.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !holding else { return }
            landed = false
            withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
        }
    }

    private func cancel() {
        holding = false
        MBSound.stop(.holdRise)
        MBHaptics.stopHold(landed: false)
        withAnimation(MBMotion.release) { scale = 1 }
        withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
    }

    private func refreshAssistive() {
        assistive = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    }
}
