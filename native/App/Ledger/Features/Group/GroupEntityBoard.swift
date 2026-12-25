import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
import Employees

struct BoardRoomSummary: ScreenSummary {
    var table: MBBoardTableSummary
    var rule: String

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
        let mine: Double = seats.first(where: { $0.isYou })?.percent ?? 0
        let owners: Int = seats.filter { !$0.isOpen }.count
        let spoken: String = "Board of \(e.boardName(key: key)), \(owners) \(owners == 1 ? "owner" : "owners"), you hold \(Figures.percentPoints(mine, decimals: 0))"
        return BoardRoomSummary(
            table: MBBoardTableSummary(seats: seats, yesPercent: 0, showsTally: false, seal: nil, dividend: nil, spoken: spoken),
            rule: room.rule)
    }
}

struct BoardTable: View {
    @Environment(GameStore.self) private var store
    var key: String

    var body: some View {
        if let s = store.summary("boardRoom." + key, { (e: GameEngine) -> BoardRoomSummary in BoardRoomSummary.make(e, key: key) }) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                BoardRound(seats: s.table.seats, spoken: s.table.spoken, note: { (seat: MBBoardSeat) -> String in BoardRound.roomNote(seat) })
                Text(s.rule).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("boardroom-rule")
            }
        }
    }
}

struct BoardRound: View {
    var seats: [MBBoardSeat]
    var spoken: String
    var note: (MBBoardSeat) -> String
    @Environment(\.dynamicTypeSize) private var type
    @State private var width: CGFloat = 320

    static let shown = 7
    private static let height: CGFloat = 330

    static func roomNote(_ seat: MBBoardSeat) -> String {
        let share: String = Figures.percentPoints(seat.percent, decimals: 0)
        return seat.isChair ? share + ", chair" : share
    }

    static func voteNote(_ seat: MBBoardSeat) -> String {
        let share: String = roomNote(seat)
        switch seat.vote {
        case .yes: return share + ", for"
        case .no: return share + ", against"
        case .away: return share + ", away"
        case .none: return share + ", not yet"
        }
    }

    static func point(_ index: Int, of count: Int, width: CGFloat) -> CGPoint {
        let angle: Double = (90 + Double(index) * 360 / Double(max(1, count))) * .pi / 180
        let across: CGFloat = max(0, width / 2 - 46)
        return CGPoint(x: width / 2 + across * CGFloat(cos(angle)), y: 150 + 112 * CGFloat(sin(angle)))
    }

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    ForEach(seats) { (s: MBBoardSeat) in
                        HStack(spacing: MB.Space.m) {
                            face(s)
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text(s.name).mbText(.bodyStrong, color: MB.ink)
                                Text(note(s)).mbText(.caption, color: MB.inkSoft)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                round
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    private var round: some View {
        let list: [MBBoardSeat] = Array(seats.prefix(Self.shown))
        let more: Int = seats.count - list.count
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        return VStack(spacing: MB.Space.s) {
            ZStack {
                Ellipse().fill(look.tile)
                    .overlay(Ellipse().strokeBorder(look.line, lineWidth: MB.Space.s))
                    .frame(width: width * 0.76, height: 140)
                    .position(x: width / 2, y: 160)
                    .accessibilityHidden(true)
                ForEach(Array(list.enumerated()), id: \.element.id) { (n: Int, s: MBBoardSeat) in
                    VStack(spacing: MB.Space.xxs) {
                        face(s)
                        Text(s.name).mbText(.name, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(note(s)).mbText(.micro, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: 92)
                    .position(Self.point(n, of: list.count, width: width))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(s.name + ", " + note(s))
                }
            }
            .frame(height: Self.height)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            if more > 0 {
                Text("\(more) more \(more == 1 ? "owner" : "owners")").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in width = max(240, w) }
    }

    private func face(_ s: MBBoardSeat) -> some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        return Group {
            if s.isYou {
                MBPortrait(look: ProfileLocal.shared.avatar, mood: nil, size: .m, label: s.name, ring: .none)
            } else {
                MBPortrait(face: s.face.map { MBArtKey.face($0.string) }, name: s.name, mood: nil, size: .m, label: s.name, ring: .none)
            }
        }
        .overlay {
            if s.vote == .yes { Circle().strokeBorder(look.gain, lineWidth: MB.Stroke.rim) }
            if s.vote == .no { Circle().strokeBorder(look.loss, lineWidth: MB.Stroke.rim) }
        }
        .opacity(s.vote == .away ? 0.4 : 1)
    }
}
