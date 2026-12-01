import SwiftUI
import UIKit

struct MBToast: View {
    let event: MBEvent
    @Environment(GameStore.self) private var store
    @Environment(MBEventCenter.self) private var center

    private var dotColor: Color {
        switch event.tone {
        case .good: return MB.gain
        case .bad: return MB.loss
        case .warn: return MB.caution
        case .info: return MB.info
        case .neutral: return MB.brassHi
        }
    }

    var body: some View {
        HStack(spacing: MB.Space.gutter) {
            lead
            Text(event.spoken)
                .mbText(.caption, color: MB.ink)
                .fontWeight(.semibold)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let amount = event.amount, let cur = store.engine?.homeCurrency {
                MBMoney(amount: amount, currency: cur, role: .smallFigure, kind: .change)
            }
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: 44)
        .frame(maxWidth: 400)
        .mbGlass(Capsule())
        .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair))
        .mbLift(.chrome)
        .contentShape(Capsule())
        .onTapGesture { open() }
        .gesture(
            DragGesture(minimumDistance: 8)
                .onEnded { v in
                    if v.translation.height < -20 { center.dismissToast(event.id) }
                }
        )
        .accessibilityHidden(true)
        .onAppear {
            AccessibilityNotification.Announcement(event.spoken).post()
            feedback()
        }
    }

    @ViewBuilder
    private var lead: some View {
        if event.face != nil {
            MBPortrait(face: event.face, mood: nil, size: .xs, label: event.title)
        } else if event.crest != nil {
            MBCrestWell(art: event.crest, size: .s44, label: event.title)
                .frame(width: 40, height: 40)
        } else {
            Circle().fill(dotColor).frame(width: 6, height: 6)
        }
    }

    private func open() {
        if let link = event.link { store.push(link) }
        center.dismissToast(event.id)
    }

    private func feedback() {
        if event.feel != nil || event.sound != nil {
            if let feel = event.feel { MBHaptics.play(feel) }
            if let cue = event.sound { MBSound.play(cue) }
            return
        }
        switch event.tone {
        case .bad, .warn:
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        case .good, .info, .neutral:
            MBSound.play(.toast)
        }
    }
}

struct MBToastHost: View {
    @Environment(MBEventCenter.self) private var center

    var body: some View {
        VStack(spacing: 6) {
            ForEach(center.toasts) { (e: MBEvent) in
                MBToast(event: e)
                    .transition(.mbToast)
                    .task(id: e.id) {
                        await Motion.sleep(center.toastDuration(e, voiceOver: UIAccessibility.isVoiceOverRunning))
                        guard !Task.isCancelled else { return }
                        center.dismissToast(e.id)
                    }
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, 8)
        .frame(maxWidth: .infinity)
        .animation(MBMotion.enter, value: center.toasts.map(\.id))
    }
}
