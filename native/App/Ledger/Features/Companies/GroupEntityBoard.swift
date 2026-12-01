import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
import Employees

struct BoardRoomSummary: ScreenSummary {
    struct Invitee: Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var percent: Double
    }

    var table: MBBoardTableSummary
    var rule: String
    var invitees: [Invitee]
    var openSeats: Int

    static func make(_ e: GameEngine, key: String) -> BoardRoomSummary {
        let room: CoOwnership.Room = CoOwnership.room(e.state, key: key)
        var seats: [MBBoardSeat] = room.members.map { (m: CoOwnership.Member) -> MBBoardSeat in
            MBBoardSeat(id: m.id, name: m.name, title: m.title, percent: m.percent ?? 0,
                        face: m.personID.flatMap { (id: Int) -> FaceKey? in FaceBook.key(of: id, in: e.state) },
                        isYou: m.isYou, isChair: m.isChair, isOpen: false, vote: .none, mood: nil)
        }
        let you: [MBBoardSeat] = seats.filter { $0.isYou }
        let rest: [MBBoardSeat] = seats.filter { !$0.isYou }.sorted { $0.percent > $1.percent }
        seats = you + rest
        for n in 0..<room.empty {
            seats.append(MBBoardSeat(id: "open:\(n)", name: "Open seat", title: "", percent: 0, face: nil,
                                     isYou: false, isChair: false, isOpen: true, vote: .none, mood: nil))
        }
        let mine: Double = seats.first(where: { $0.isYou })?.percent ?? 0
        let owners: Int = seats.filter { !$0.isOpen }.count
        let spoken: String = "Board of \(e.boardName(key: key)), \(owners) \(owners == 1 ? "owner" : "owners"), you hold \(Int(mine.rounded())) percent"
        return BoardRoomSummary(
            table: MBBoardTableSummary(seats: seats, yesPercent: 0, showsTally: false, seal: nil, dividend: nil, spoken: spoken),
            rule: room.rule,
            invitees: room.invitees.map { (i: CoOwnership.Invitee) -> Invitee in Invitee(id: i.id, name: i.name, percent: i.percent) },
            openSeats: room.empty)
    }
}

struct BoardTable: View {
    @Environment(GameStore.self) private var store
    @Namespace private var ns
    var engine: GameEngine
    var key: String

    var body: some View {
        if let s = store.summary("boardRoom." + key, { (e: GameEngine) -> BoardRoomSummary in BoardRoomSummary.make(e, key: key) }) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    MBBoardTable(summary: s.table, namespace: ns)
                    Text(s.rule).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("boardroom-rule")
                }
                .mbCard()
                if !s.invitees.isEmpty {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text("Could be invited").mbText(.cardTitle, color: MB.ink)
                        VStack(spacing: 0) {
                            ForEach(s.invitees) { (i: BoardRoomSummary.Invitee) in
                                MBRow(title: i.name, subtitle: "\(Int(saturating: i.percent.rounded()))% \u{00B7} a seat from \(Int(saturating: CoOwnership.seatFromPercent))%", leading: {
                                    MBPortrait(face: nil, name: i.name, mood: nil, size: .s, label: i.name, ring: .none)
                                })
                            }
                        }
                        .mbCard()
                    }
                }
            }
        }
    }
}
