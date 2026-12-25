import SwiftUI
import GameCore
import LateGame
import Property
import Simulation

struct NewPlayerHeadStart: View {
    var key: CityKey
    var show: (String) -> Void
    @Environment(GameStore.self) private var store
    @AppStorage("headstart.closed") private var closed = false

    var body: some View {
        if !closed, let engine = store.engine {
            let protection: NewPlayerProtectionRead = engine.newPlayerProtection
            if protection.active {
                card(protection, starter: store.cityMapSummary(key)?.read?.places.first { $0.place.starter && $0.status == .free })
            }
        }
    }

    private func card(_ p: NewPlayerProtectionRead, starter: CityPlaceRead?) -> some View {
        let days: Int = LateTuning.bundled.newPlayer.days
        let day: Int = max(0, days - p.daysLeft)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("You are new, so you get a head start").mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Text("Day \(day) of \(days). You are level \(store.engine?.playerLevel.level ?? 1).").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Button {
                    closed = true
                } label: {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
            }
            MBProgressBar(fraction: Double(day) / Double(max(1, days)), tint: MB.gain, height: 7)
            CityAreaRow(icon: .check, tint: MB.gain, title: "Starter plots only new players can buy")
            CityAreaRow(icon: .check, tint: MB.gain, title: "Some local customers are kept for you")
            BuildLine(label: "Starter plots you may buy", value: "1")
            BuildLine(label: "Keep it before you can sell", value: "90 days")
            BuildLine(label: "Protection ends", value: "Day \(days) or level \(p.endsAtLevel)")
            if let starter {
                Button("See a starter plot") {
                    closed = true
                    show(starter.id)
                }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("headstart-plot")
            }
        }
        .padding(MB.Space.page)
        .mbCard()
        .padding(MB.Space.page)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("headstart-card")
    }
}
