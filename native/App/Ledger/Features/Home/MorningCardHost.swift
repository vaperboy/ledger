import SwiftUI
import UIKit
import Observation

@MainActor @Observable
final class HomeScrollTarget {
    enum Kind: String { case decision }

    static let shared = HomeScrollTarget()
    var request: String?

    func first(_ kind: Kind) { request = "first.\(kind.rawValue)" }
}

struct MorningCardHost: ViewModifier {
    var summary: MorningSummary? = nil
    var dismiss: (() -> Void)? = nil

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var drag: CGFloat = 0
    @State private var touches: Int = 0

    private var current: MorningSummary? { store.events.alarmPending ? nil : (summary ?? store.morning) }

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack(alignment: .bottom) {
                    if let s = current {
                        MB.scrim.opacity(0.4 / 0.6)
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture { finish(feedback: true) }
                            .accessibilityElement()
                            .accessibilityLabel("Dismiss")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("daily-continue")
                            .transition(.opacity.animation(.easeOut(duration: 0.2)))
                        MBMorningCard(summary: s, onNeeds: needs)
                            .padding(.horizontal, MB.Space.page)
                            .padding(.bottom, MB.Space.tabBarClearance - MB.Space.l)
                            .offset(y: drag)
                            .gesture(
                                DragGesture()
                                    .onChanged { (v: DragGesture.Value) in
                                        touches += 1
                                        drag = max(0, v.translation.height)
                                    }
                                    .onEnded { (v: DragGesture.Value) in
                                        if v.translation.height > 80 || v.velocity.height > 300 {
                                            finish(feedback: true)
                                        } else {
                                            withAnimation(MBMotion.enter) { drag = 0 }
                                        }
                                    }
                            )
                            .accessibilityIdentifier("daily-report")
                            .accessibilityAddTraits(.isModal)
                            .accessibilityAction(.escape) { finish(feedback: false) }
                            .accessibilityAction(named: "Dismiss") { finish(feedback: false) }
                            .transition(.mbSheet)
                            .task(id: s.id) { await land(s) }
                            .task(id: touches) { await idle() }
                    }
                }
                .animation(MBMotion.enter, value: current?.id)
            }
    }

    private func land(_ s: MorningSummary) async {
        await MBMotion.sleep(reduceMotion ? 0.15 : 0.45)
        guard !Task.isCancelled else { return }
        if s.cashLow {
            MBHaptics.play(.cashLow)
            MBSound.play(.cashLow)
        } else {
            MBHaptics.play(.cardLand)
        }
    }

    private func idle() async {
        await MBMotion.sleep(UIAccessibility.isVoiceOverRunning ? 16 : 8)
        guard !Task.isCancelled else { return }
        finish(feedback: false)
    }

    private func needs() {
        HomeScrollTarget.shared.first(.decision)
        finish(feedback: false)
    }

    private func finish(feedback: Bool) {
        if feedback { MBHaptics.play(.close) }
        drag = 0
        if let dismiss { dismiss() } else { store.dismissMorning() }
    }
}

extension View {
    func morningCardHost() -> some View { modifier(MorningCardHost()) }
}
