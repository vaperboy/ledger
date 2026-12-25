import SwiftUI
import GameCore
import Simulation
import OnlineLogic

enum MuseumLoanWords {
    static func day(_ day: String) -> String {
        EventDays.date(day)?.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.wide)) ?? day
    }
}

struct MuseumLoanCard: View {
    var title: String
    var line: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbFace(15, 700, LateGameTones.wall)
            Text(line).mbFace(12, 500, LateGameTones.wall)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(LateGameTones.plinth))
        .accessibilityElement(children: .combine)
    }
}

struct MuseumLoansBlock: View {
    var received: [MuseumLoan]
    var lent: [MuseumLendable]
    var given: [MuseumGivenLoan]

    var body: some View {
        ForEach(received) { (l: MuseumLoan) in
            MuseumLoanCard(title: l.title, line: "On loan from \(l.name ?? "a player") until \(MuseumLoanWords.day(l.until))")
        }
        ForEach(lent) { (piece: MuseumLendable) in
            let to: String = given.first { $0.thingID == piece.id }?.name ?? "a friend"
            MuseumLoanCard(title: piece.title, line: "Lent to \(to) until \(MuseumLoanWords.day(piece.lentUntil ?? ""))")
        }
    }
}

struct LendPiecePage: View {
    var piece: MuseumLendable
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @State private var targets: [MuseumLendTarget]?
    @State private var borrower = ""
    @State private var days = 14
    @State private var working = false
    @State private var problem: String?

    private static let lengths: [Int] = [7, 14, 28]

    var body: some View {
        MBTaskPage(title: "Lend a piece") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MuseumPicture(source: MuseumArt.thing(kind: piece.kind, artItemID: piece.artItemID), size: CGSize(width: 220, height: 120))
                    .frame(maxWidth: .infinity)
                    .padding(MB.Space.page)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(LateGameTones.wall))
                Text(piece.title).mbText(.storyTitle)
                Text("It stays yours. It comes home by itself.").mbText(.body, color: MB.inkSoft)
                content
                if let problem { Text(problem).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .mbPageLook(MBAppLook.museum)
        .task { await load() }
    }

    @ViewBuilder private var content: some View {
        if let targets {
            if targets.isEmpty {
                MBEmptyState.nothingYet(title: "No friend has a museum open yet")
            } else {
                let chosen: MuseumLendTarget? = targets.first { $0.owner == borrower } ?? targets.first { $0.room > 0 }
                let back: String = EventDays.after(days)
                Text("Lend it to").mbText(.name)
                ForEach(targets) { (t: MuseumLendTarget) in
                    MBChoiceRow(title: "\(t.name ?? "A player")'s museum", subtitle: t.room == 0 ? "No room left" : "Has room for \(t.room) more",
                                selected: t.owner == chosen?.owner) {
                        if t.room > 0 { borrower = t.owner }
                    }
                    .accessibilityIdentifier("lend-to-\(t.owner)")
                }
                Text("For how long").mbText(.name)
                MBSegmented(selection: $days, items: Self.lengths, title: { (d: Int) -> String in d == 7 ? "1 week" : "\(d / 7) weeks" }, style: .tabs, label: "For how long")
                MuseumLoanCard(title: piece.title, line: "On loan from you until \(MuseumLoanWords.day(back))")
                Button("Lend until \(MuseumLoanWords.day(back))") { if let chosen { lend(chosen) } }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(working || chosen == nil)
                    .accessibilityIdentifier("lend-confirm")
                Text("While it is away you cannot sell it or show it at home.").mbText(.caption, color: MB.inkSoft)
            }
        } else if problem == nil {
            MBSkeletonCard(kind: .half)
        }
    }

    private func load() async {
        do {
            targets = try await online.service.museumLendTargets()
            problem = nil
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }

    private func lend(_ target: MuseumLendTarget) {
        working = true
        Task {
            do {
                let answer: MuseumLendAnswer = try await online.service.lendToMuseum(borrower: target.owner, thing: piece.id, title: piece.title,
                                                                                     kind: piece.kind, artItemID: piece.artItemID, days: days)
                let id: String = piece.id
                store.act { (e: inout GameEngine) in _ = e.lendToMuseum(id, until: answer.until) }
                if let home = store.engine?.museumHome { try? await MuseumActions.open(home, store: store, online: online) }
                MBHaptics.play(.sealThud)
                dismiss()
            } catch {
                problem = (error as? OnlineError)?.errorDescription
                await load()
            }
            working = false
        }
    }
}
