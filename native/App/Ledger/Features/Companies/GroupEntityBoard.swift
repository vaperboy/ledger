import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct BoardTable: View {
    var engine: GameEngine
    var key: String

    var body: some View {
        let room: CoOwnership.Room = CoOwnership.room(engine.state, key: key)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            LedgerSection(title: "At the table", rule: false, trailing: {
                if room.empty > 0 { Text("\(room.empty) open").textStyle(.caption, tint: Theme.inkFaint) }
            }) {
                VStack(spacing: 0) {
                    ForEach(Array(room.members.enumerated()), id: \.element.id) { (n: Int, m: CoOwnership.Member) in
                        memberRow(m, first: n == 0)
                    }
                    ForEach(0..<room.empty, id: \.self) { (n: Int) in
                        emptySeat(first: room.members.isEmpty && n == 0)
                    }
                }
            }
            Text(room.rule).textStyle(.caption, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("boardroom-rule")
            if !room.invitees.isEmpty {
                LedgerSection(title: "Could be invited", rule: false) {
                    VStack(spacing: 0) {
                        ForEach(Array(room.invitees.enumerated()), id: \.element.id) { (n: Int, i: CoOwnership.Invitee) in
                            line(first: n == 0, lead: { avatar(initials(i.name)) }, title: i.name,
                                 sub: "\(Int(saturating: i.percent.rounded()))% \u{00B7} a seat from \(Int(saturating: CoOwnership.seatFromPercent))%")
                        }
                    }
                }
            }
        }
    }

    private func memberRow(_ m: CoOwnership.Member, first: Bool) -> some View {
        let sub: String = m.title + (m.percent.map { (p: Double) -> String in " \u{00B7} \(Int(saturating: p.rounded()))%" } ?? "")
        return line(first: first, lead: { lead(m) }, title: m.name, sub: sub, chip: m.isChair ? "Chair" : "")
    }

    @ViewBuilder private func lead(_ m: CoOwnership.Member) -> some View {
        if m.isYou { PlayerAvatar(name: m.name, isYou: true, size: 32) } else { personLead(m.personID, m.name) }
    }

    private func emptySeat(first: Bool) -> some View {
        line(first: first, lead: {
            Circle().strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(width: 32, height: 32)
                .overlay(LedgerGlyph(glyph: Glyph.person, size: Theme.Icon.small, tint: Theme.inkFaint))
        }, title: "Open seat", sub: "", muted: true)
    }

    private func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").prefix(2).compactMap { $0.first }
        return String(parts).uppercased()
    }

    private func avatar(_ text: String) -> some View {
        Text(text).textStyle(.caption, tint: Theme.accent, weight: .medium)
            .frame(width: 32, height: 32)
            .background(Circle().fill(Theme.surface))
    }

    @ViewBuilder private func personLead(_ id: Int?, _ name: String) -> some View {
        if let id, let p = engine.state.people[id] {
            ThumbnailView(kind: .person, key: p.role, size: 32, initials: name, face: p.faceKey)
        } else {
            avatar(initials(name))
        }
    }

    private func line<Lead: View>(first: Bool, @ViewBuilder lead: () -> Lead, title: String, sub: String, chip: String = "", muted: Bool = false) -> some View {
        HStack(spacing: Theme.Space.m) {
            lead()
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(title).textStyle(.headline, tint: muted ? Theme.inkFaint : nil).lineLimit(1)
                if !sub.isEmpty { Text(sub).textStyle(.caption, tint: Theme.inkFaint).lineLimit(1) }
            }
            if !chip.isEmpty { Chip(text: chip, tint: Theme.gold) }
            Spacer(minLength: Theme.Space.s)
        }
        .padding(.vertical, Theme.Space.s)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .overlay(alignment: .top) { if !first { Hairline() } }
    }
}
