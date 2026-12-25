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

    @State private var opened = false

    var body: some View {
        VStack(spacing: 0) {
            if !closed, LandmarkShelf.shared.tapped == nil, let engine = store.engine {
                let protection: NewPlayerProtectionRead = engine.newPlayerProtection
                if protection.active { banner }
            }
        }
        .navigationDestination(isPresented: $opened) { page }
        .task {
            if let service = online?.service { server = try? await service.newPlayerState() }
        }
        .closesOnRetap(of: .build) { opened = false }
    }

    private var banner: some View {
        HStack(spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.tick)
                opened = true
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text("Your new player head start").mbText(.bodyStrong).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: MB.Space.xs)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("headstart-card")
            Button {
                closed = true
            } label: {
                MBIconView(.close, size: MB.Icon.m, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Close")
        }
        .mbCard()
        .padding(.horizontal, MB.Space.s)
        .padding(.bottom, MB.Space.s)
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
        let days: Int = LateTuning.bundled.newPlayer.days
        let day: Int = max(0, days - p.daysLeft)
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
