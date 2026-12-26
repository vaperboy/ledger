import SwiftUI
import GameCore
import LateGame
import Property
import Simulation

struct NewPlayerHeadStart: View {
    var key: CityKey
    var show: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var server: NewPlayerStateRead?
    @AppStorage("headstart.closed") private var closed = false

    var asRow = false

    @State private var opened = false

    var body: some View {
        VStack(spacing: 0) {
            if asRow || !closed && LandmarkShelf.shared.tapped == nil, let engine = store.engine {
                let protection: NewPlayerProtectionRead = engine.newPlayerProtection
                if protection.active { banner(protection) }
            }
        }
        .navigationDestination(isPresented: $opened) { page }
        .task {
            if let service = online?.service { server = try? await service.newPlayerState() }
        }
        .closesOnRetap(of: .build) { opened = false }
    }

    private static func day(_ p: NewPlayerProtectionRead) -> (now: Int, of: Int) {
        let days: Int = LateTuning.bundled.newPlayer.days
        return (max(0, days - p.daysLeft), days)
    }

    private func banner(_ p: NewPlayerProtectionRead) -> some View {
        let day = Self.day(p)
        return CityLineCard(title: "You have a head start", line: "Day \(day.now) of \(day.of). Tap to see what you get.", identifier: "headstart-card",
                            close: asRow ? nil : { closed = true }) { opened = true }
    }

    private var page: some View {
        MBTaskPage(title: "Head start") {
            if let engine = store.engine {
                card(engine.newPlayerProtection, starter: store.cityMapSummary(key)?.read?.places.first { $0.place.starter && $0.status == .free })
            }
        }
        .environment(store)
        .mbPageLook(MBAppLook.city)
    }

    private func card(_ p: NewPlayerProtectionRead, starter: CityPlaceRead?) -> some View {
        let days: Int = Self.day(p).of
        let day: Int = Self.day(p).now
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("You are new, so you get a head start").mbText(.name).fixedSize(horizontal: false, vertical: true)
                GameDaysLabel("Day \(day) of \(days). You are level \(store.engine?.playerLevel.level ?? 1).")
            }
            MBProgressBar(fraction: Double(day) / Double(max(1, days)), tint: MB.gain, height: 7)
            if server?.isNew != false { CityAreaRow(icon: .check, tint: MB.gain, title: "Starter plots only new players can buy") }
            CityAreaRow(icon: .check, tint: MB.gain, title: "Some local customers are kept for you")
            if server?.isNew != false {
                BuildLine(label: "Starter plots you may buy", value: "1")
                BuildLine(label: "Keep it before you can sell", value: RealTimeWords.days(90))
            }
            Text("Ends at day \(days) of your game, level \(p.endsAtLevel), or \(days) real days after you joined.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("headstart-ends")
            if let starter, server?.isNew != false {
                Button("See a starter plot") {
                    opened = false
                    closed = true
                    show(starter.id)
                }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("headstart-plot")
            }
        }
        .mbCard()
    }
}
