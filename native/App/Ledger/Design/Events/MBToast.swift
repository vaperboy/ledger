import SwiftUI
import UIKit

struct MBToast: View {
    let event: MBEvent
    @Environment(GameStore.self) private var store
    @Environment(MBEventCenter.self) private var center
    @Environment(\.mbPalette) private var palette

    private var dotColor: Color {
        switch event.tone {
        case .good: return MB.gain
        case .bad: return MB.loss
        case .warn: return MB.caution
        case .info: return MB.info
        case .neutral: return MB.brassHi
        }
    }

    private var isMoneyForm: Bool {
        guard event.amount != nil else { return false }
        switch event.family {
        case .moneyIn, .moneyOut, .reward: return true
        default: return false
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
                if isMoneyForm {
                    MBMoney(amount: amount, currency: cur, role: .cardFigure, kind: .change)
                        .lineLimit(1)
                } else {
                    MBMoney(amount: amount, currency: cur, role: .smallFigure, kind: .change)
                }
            }
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: isMoneyForm ? 56 : 44)
        .frame(maxWidth: 400)
        .background(Capsule().fill(palette.popupFill))
        .overlay(Capsule().strokeBorder(palette.edge, lineWidth: MB.Stroke.hair))
        .mbLift(.chrome)
        .contentShape(Capsule())
        .onTapGesture { open() }
        .gesture(
            DragGesture(minimumDistance: 8)
                .onEnded { v in
                    if v.translation.height > 20 { center.dismissToast(event.id) }
                }
        )
        .accessibilityIdentifier("event-toast")
        .accessibilityHidden(true, isEnabled: !TestHooks.shared.urlsAllowed)
        .onAppear {
            AccessibilityNotification.Announcement(event.spoken).post()
            feedback()
            if event.cueTwice {
                Task {
                    await MBMotion.sleep(0.5)
                    MBHaptics.play(.cashLow)
                }
            }
        }
    }

    @ViewBuilder
    private var lead: some View {
        if event.face != nil {
            MBPortrait(face: event.face, mood: nil, size: .xs, label: event.title)
        } else if event.crest != nil {
            CompanyCrest(art: event.crest, size: .s44, label: event.title)
                .scaleEffect(28.0 / 44.0)
                .frame(width: 28, height: 28)
        } else {
            Circle().fill(dotColor).frame(width: 6, height: 6)
        }
    }

    private func open() {
        if event.link == .app(.reviews), let company = event.companyID { store.openReviews(companyID: company) } else if let link = event.link { store.push(link) }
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
                        await MBMotion.sleep(center.toastDuration(e, voiceOver: UIAccessibility.isVoiceOverRunning))
                        guard !Task.isCancelled else { return }
                        center.dismissToast(e.id)
                    }
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MBTabBarMetrics.height + MB.Space.s)
        .frame(maxWidth: .infinity)
        .animation(MBMotion.enter, value: center.toasts.map(\.id))
        .mbPopupDressed()
    }
}
