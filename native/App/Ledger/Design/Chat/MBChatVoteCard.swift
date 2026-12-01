import SwiftUI

private struct ChatTally: View {
    let yesShare: Double
    let needed: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(MB.well)
                Capsule().fill(MB.brassHi).frame(width: geo.size.width * min(max(yesShare, 0), 1))
                Rectangle().fill(MB.ink).frame(width: 2).offset(x: geo.size.width * min(max(needed, 0), 1) - 1)
            }
        }
        .frame(height: 6)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

private struct MBShowTableKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var mbShowTable: (() -> Void)? {
        get { self[MBShowTableKey.self] }
        set { self[MBShowTableKey.self] = newValue }
    }
}

struct MBChatVoteCard: View {
    let vote: MBChatVote
    var animated = true

    @Environment(\.mbShowTable) private var showTable

    @State private var lit: Int = 0

    private var settled: Int { animated ? lit : vote.seats.count }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ChatTally(yesShare: vote.yesShare, needed: vote.needed)
            HStack(spacing: MB.Space.s) {
                ForEach(Array(vote.seats.enumerated()), id: \.offset) { (i: Int, seat: MBChatVote.Seat) in
                    let on: Bool = i < settled
                    MBPortrait(face: seat.face, name: seat.name, mood: nil, size: .xs, label: seat.name, ring: .none)
                        .overlay(Circle().strokeBorder(on ? (seat.yes == true ? MB.brassHi : MB.inkFaint) : MB.hair, lineWidth: 2).padding(-2))
                        .animation(MBMotion.fade, value: on)
                }
                Spacer(minLength: 0)
            }
            if let result = vote.result, settled >= vote.seats.count {
                MBSeal(text: result == .carried ? "Carried" : "Rejected", tone: .gold,
                       feel: result == .carried ? .sealThud : .outcomeBad, cue: result == .carried ? .stamp : .outcomeBad)
                    .transition(.opacity)
            }
            if let showTable {
                Button("Show the table") { MBHaptics.play(.tick); showTable() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("board-show-table")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .task {
            guard animated else { return }
            while lit < vote.seats.count {
                try? await Task.sleep(for: .milliseconds(220))
                if Task.isCancelled { return }
                lit += 1
                MBHaptics.play(.tick)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var label: String {
        let yes: Int = vote.seats.filter { $0.yes == true }.count
        let tail: String = vote.result.map { $0 == .carried ? " Carried." : " Rejected." } ?? ""
        return "Vote: \(yes) of \(vote.seats.count) in favour.\(tail)"
    }
}
