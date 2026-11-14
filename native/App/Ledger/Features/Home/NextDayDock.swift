import SwiftUI
import Simulation

struct NextDayDock: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var engine: GameEngine
    @State private var dayRing: Double = 0

    static let height: CGFloat = 56
    static let gap: CGFloat = Theme.Space.m
    static let reserve: CGFloat = height + gap

    private var over: Bool { engine.state.isGameOver }
    private var blockID: Int? { store.blockingMessageID }

    var body: some View {
        // Ticks once a second so the wait for the next ready day counts down.
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: Theme.Space.s) { storeButton; pill(engine.dayPace()) }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, Theme.Space.page)
        .onChange(of: store.isAdvancing) { _, running in
            guard running else { return }
            dayRing = 0
            if reduceMotion { dayRing = 1 } else { withAnimation(.linear(duration: 0.35)) { dayRing = 1 } }
        }
    }

    private var storeButton: some View {
        Button {
            Haptics.tap()
            store.openApp(.store)
        } label: {
            LedgerGlyph(glyph: PhoneApp.store.glyph, size: Theme.Icon.medium, tint: PhoneApp.store.tint)
                .frame(width: 44, height: 44)
                .glassCapsule()
                .overlay(Circle().strokeBorder(Theme.accent.opacity(0.3), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Store")
        .accessibilityIdentifier("home-store")
    }

    private func pill(_ pace: DayPacing.Status) -> some View {
        let busy: Bool = store.isAdvancing
        let day: Int = min(7, engine.state.day + 1)
        let resting: Bool = !over && !busy && blockID == nil && pace.ready < 1
        let title: String = over ? "Game over" : busy ? "Running" : blockID != nil ? "Answer first" : resting ? "Next day in \(Int(pace.wait.rounded(.up)))s" : "Next day"
        let caption: String = resting ? "Your companies are running" : "Day \(day) of 7"
        let fraction: Double = busy ? dayRing : 0
        return Button {
            Haptics.tap()
            if let id = blockID { store.openApp(.inbox, request: .message(id)) }
            else { store.nextDay() }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "play.fill").font(.callout.weight(.bold)).foregroundStyle(Theme.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).textStyle(.headline, tint: Theme.ink).lineLimit(1)
                    Text(caption).textStyle(.caption, tint: Theme.inkSoft, numeric: true).lineLimit(1)
                }
            }
            .padding(.horizontal, Theme.Space.xl)
            .frame(minWidth: Self.height, minHeight: Self.height)
            .glassCapsule()
            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1.5))
            .overlay(
                Capsule().trim(from: 0, to: fraction)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .opacity(fraction > 0 ? 1 : 0)
                    .animation(Motion.quick(reduceMotion), value: fraction)
            )
            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .coachAnchor(.nextDay)
        .disabled(over || (busy || (blockID == nil && store.reportSheet != nil)))
        .opacity(resting ? 0.7 : 1)
        .accessibilityLabel(title)
        .accessibilityValue(caption)
        .accessibilityIdentifier("next-day")
    }
}

struct DayChip: Equatable, Identifiable {
    var id: UUID
    var day: Int
    var netWorthChange: Double
    var cashChange: Double
    var profit: Double? = nil
}
