import SwiftUI
import UIKit

enum MBHoldPhase {
    case began(Date, duration: Double)
    case cancelled
    case landed
}

struct MBHoldButton: View {
    enum Tone { case gold, danger }

    let title: String
    let doneTitle: String
    var tone: Tone = .gold
    var duration: Double = 1.1
    let action: () -> Void
    var awaits = false
    var asyncAction: (() async -> Bool)? = nil
    var riseSound: MBSoundCue = .holdRise
    var landSound: MBSoundCue? = .stamp
    var onPhase: ((MBHoldPhase) -> Void)?

    var identifier = "confirm-go"
    @State private var progress: Double = 0
    @State private var holding = false
    @State private var landed = false
    @State private var scale: CGFloat = 1
    @State private var waiting = false
    @State private var keyboardUp = false
    @State private var closingKeyboard = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbArea) private var area

    init(title: String, doneTitle: String, tone: Tone = .gold, duration: Double = 1.1, identifier: String = "confirm-go",
         riseSound: MBSoundCue = .holdRise, landSound: MBSoundCue? = .stamp, onPhase: ((MBHoldPhase) -> Void)? = nil,
         action: @escaping () -> Void) {
        self.title = title
        self.doneTitle = doneTitle
        self.tone = tone
        self.duration = duration
        self.identifier = identifier
        self.riseSound = riseSound
        self.landSound = landSound
        self.onPhase = onPhase
        self.action = action
    }

    init(title: String, doneTitle: String, tone: Tone = .gold, duration: Double = 1.1, identifier: String = "confirm-go", awaits: Bool, action: @escaping () async -> Bool) {
        self.title = title
        self.doneTitle = doneTitle
        self.tone = tone
        self.duration = duration
        self.identifier = identifier
        self.action = {}
        self.awaits = awaits
        self.asyncAction = action
    }

    private var colour: Color { tone == .gold ? (paper ? area.paperButton : MB.brass) : MB.loss }
    private var ringColour: Color { tone == .gold ? (paper ? area.paperButton : MB.brassHi) : MB.loss }

    var body: some View {
        face
            .onLongPressGesture(minimumDuration: duration, maximumDistance: 12, perform: { if !closingKeyboard { land() } }, onPressingChanged: pressing)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { (_: Notification) in keyboardUp = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { (_: Notification) in keyboardUp = false }
            .opacity(isEnabled ? 1 : 0.4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(waiting ? "Working" : "")
            .accessibilityHint("Double tap to confirm")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { land() }
            .accessibilityIdentifier(identifier)
    }

    private var face: some View {
        let shape = Capsule()
        return HStack(spacing: MB.Space.s) {
            Group {
                if waiting {
                    MBLoadingDots(color: colour)
                } else {
                    Text(landed ? doneTitle : title)
                        .mbText(.buttonL, color: colour)
                        .lineLimit(1)
                }
            }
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
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    private func pressing(_ down: Bool) {
        guard isEnabled, !landed else { return }
        if down && keyboardUp {
            closingKeyboard = true
            KeyboardDismiss.hide()
            return
        }
        if !down && closingKeyboard {
            closingKeyboard = false
            return
        }
        if down {
            holding = true
            withAnimation(MBMotion.pressDown) { scale = 0.98 }
            withAnimation(MBMotion.timed(.linear, duration * TestHooks.shared.slow)) { progress = 1 }
            MBHaptics.play(.holdClimb, duration: duration)
            MBSound.play(riseSound)
            onPhase?(.began(Date(), duration: duration * TestHooks.shared.slow))
        } else if holding {
            holding = false
            withAnimation(MBMotion.timed(.easeOut, 0.2)) { progress = 0 }
            withAnimation(MBMotion.release) { scale = 1 }
            MBHaptics.stop(.holdClimb)
            MBHaptics.play(.holdCancel)
            MBSound.stop(riseSound)
            onPhase?(.cancelled)
        }
    }

    private func land() {
        guard isEnabled, !landed else { return }
        holding = false
        landed = true
        progress = 1
        MBSound.stop(riseSound)
        scale = 0.96
        withAnimation(MBMotion.reward) { scale = 1 }
        MBHaptics.play(.holdLand)
        if let asyncAction {
            waiting = true
            Task { @MainActor in
                let ok = await asyncAction()
                waiting = false
                if ok {
                    if let landSound { MBSound.play(landSound) }
                    onPhase?(.landed)
                } else {
                    landed = false
                    withAnimation(MBMotion.timed(.easeOut, 0.2)) { progress = 0 }
                    MBHaptics.play(.refuse)
                    MBSound.play(.refuse)
                    onPhase?(.cancelled)
                }
            }
            return
        }
        if let landSound { MBSound.play(landSound) }
        onPhase?(.landed)
        DispatchQueue.main.async { action() }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !holding else { return }
            landed = false
            withAnimation(MBMotion.timed(.easeOut, 0.2)) { progress = 0 }
        }
    }
}
