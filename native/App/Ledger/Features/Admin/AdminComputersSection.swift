import SwiftUI
import Countries

struct AdminComputersSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?

    var body: some View {
        if let computers = model.computers {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                controls(computers)
                players(computers)
            }
        } else if model.computersUnavailable {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                AdminHeading(title: "Computer players", note: "Not available yet. This needs the next server update.")
            }
        }
    }

    private func controls(_ computers: AdminComputerPlayers) -> some View {
        let allPaused: Bool = computers.paused == computers.count
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Computer players", note: "Each country has traders who keep the player market stocked and townsfolk who run businesses. Changes apply to every player and are logged.")
            AdminCard {
                AdminSplit {
                    AdminRow(title: allPaused ? "All paused" : "\(computers.count - computers.paused) running", detail: "\(computers.count) computer players, \(computers.paused) paused")
                    Button(allPaused ? "Resume all" : "Pause all") {
                        MBHaptics.play(.tick)
                        let pause: Bool = !allPaused
                        pending = PendingAction.online(
                            title: pause ? "Pause all computer players?" : "Resume all computer players?",
                            effect: pause ? "no computer player restocks or lists again until you resume. Their listings and cash stay as they are. It is logged."
                                : "every computer player restocks and lists again at its next weekly run. It is logged.",
                            button: pause ? "Pause all" : "Resume all", tone: pause ? .warning : .success, icon: pause ? "pause.circle" : "play.circle") {
                            Task { await model.setAllComputersPaused(pause, reason: pause ? "paused from the Admin app" : "resumed from the Admin app") }
                        }
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .disabled(model.busy)
                    .accessibilityIdentifier("admin-computers-pause-all")
                }
            }
        }
    }

    private func players(_ computers: AdminComputerPlayers) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Players", note: "By country. Cash is in each player's own currency.")
            AdminCard {
                VStack(spacing: 0) {
                    ForEach(Array(computers.players.enumerated()), id: \.element.id) { (i: Int, p: AdminComputerPlayer) in
                        if i > 0 { MBHairline() }
                        AdminComputerRow(model: model, player: p, pending: $pending)
                    }
                }
            }
        }
    }
}

private struct AdminComputerRow: View {
    let model: AdminModel
    let player: AdminComputerPlayer
    @Binding var pending: PendingAction?
    @State private var listings: [AdminComputerListing]?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            AdminSplit(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(player.name).mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(player.key + " \u{00B7} \(player.listings) listings \u{00B7} \(player.runs) runs").mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(NumberStyle.home.number(player.cash)).mbText(.rowFigure, color: MB.ink)
            }
            AdminSplit {
                MBStatusPill(text: player.paused ? "Paused" : "Running", state: player.paused ? .tight : .ok)
                if let last = player.lastRun {
                    Text("Last run " + Date(timeIntervalSince1970: last).formatted(.relative(presentation: .named))).mbText(.caption, color: MB.inkFaint)
                }
            }
            HStack(spacing: MB.Space.s) {
                Spacer(minLength: 0)
                Button(listings == nil ? "Listings" : "Hide") {
                    MBHaptics.play(.tick)
                    if listings == nil { Task { listings = await model.computerListings(player) } } else { listings = nil }
                }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .accessibilityIdentifier("admin-computer-listings-" + player.key)
                Button(player.paused ? "Resume" : "Pause") {
                    MBHaptics.play(.tick)
                    let pause: Bool = !player.paused
                    pending = PendingAction.online(
                        title: (pause ? "Pause " : "Resume ") + player.name + "?",
                        effect: pause ? "it stops restocking and listing. What it already lists stays. It is logged." : "it restocks and lists again at its next weekly run. It is logged.",
                        button: pause ? "Pause" : "Resume", tone: pause ? .warning : .success, icon: pause ? "pause.circle" : "play.circle") {
                        Task { await model.setComputerPaused(player, pause, reason: pause ? "paused from the Admin app" : "resumed from the Admin app") }
                    }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .disabled(model.busy)
                .accessibilityIdentifier("admin-computer-pause-" + player.key)
            }
            if let listings {
                if listings.isEmpty {
                    Text("No live listings.").mbText(.caption, color: MB.inkSoft)
                }
                ForEach(listings) { (l: AdminComputerListing) in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(l.quantity) \u{00D7} " + (l.good ?? l.kind)).mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Text(NumberStyle.home.number(l.unitPrice) + " " + l.currency).mbText(.caption, color: MB.ink)
                    }
                }
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
