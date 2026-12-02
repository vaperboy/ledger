import SwiftUI

// The engine gives mood as a word; the portrait ring needs a share of the circle.
enum MoodScale {
    static func value(_ word: String) -> Double? {
        switch word {
        case "Happy": return 0.9
        case "Content": return 0.7
        case "Mixed": return 0.5
        case "Unhappy": return 0.25
        case "Leaving": return 0.08
        default: return nil
        }
    }

    static func pill(_ word: String) -> MBStatusPill.State {
        switch word {
        case "Happy", "Content": return .ok
        case "Mixed", "Unhappy": return .tight
        case "Leaving": return .bad
        default: return .closed
        }
    }
}

struct SeatPortrait: View {
    var personID: Int?
    var face: String?
    var mood: Double?
    var size: MBPortrait.Size

    @Environment(\.mbMotion) private var motion
    @State private var visible = false
    @State private var shownID: Int?
    @State private var leaving = false
    @State private var arriving = false
    @State private var dropped = false

    private var key: MBArtKey? { FaceKey(face) == nil ? nil : face.map { MBArtKey.face($0) } }

    var body: some View {
        ZStack {
            if shownID == nil {
                MBPortrait.vacant(size: size)
                    .transition(.opacity)
            } else {
                MBPortrait(face: key, mood: mood, size: size, label: "", state: leaving ? .leaving : (arriving ? .new : .rest))
                    .offset(y: dropped ? 0 : -12)
                    .scaleEffect(dropped ? 1 : 0.8)
                    .opacity(dropped ? 1 : 0)
                    .transition(.opacity)
            }
        }
        .onAppear {
            shownID = personID
            dropped = personID != nil
        }
        .onScrollVisibilityChange(threshold: 0.2) { visible = $0 }
        .onChange(of: personID) { old, new in
            if !visible {
                shownID = new
                dropped = new != nil
                return
            }
            if old == nil, new != nil {
                join(new)
            } else if old != nil, new == nil {
                leave()
            } else {
                shownID = new
            }
        }
    }

    private func join(_ id: Int?) {
        dropped = false
        arriving = true
        leaving = false
        withAnimation(MBMotion.resolved(MBMotion.Curve.fade, motion)) { shownID = id }
        withAnimation(MBMotion.resolved(MBMotion.Curve.enter, motion)) { dropped = true }
        MBHaptics.play(.personJoin)
        MBSound.play(.personJoin)
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            arriving = false
        }
    }

    private func leave() {
        leaving = true
        MBHaptics.play(.personLeave)
        MBSound.play(.personLeave)
        Task {
            try? await Task.sleep(for: .seconds(0.4))
            withAnimation(MBMotion.resolved(MBMotion.Curve.fade, motion)) { shownID = nil }
            leaving = false
        }
    }
}

// Faces the player just hired or let go: only these animate on the wall; changes from the day apply quietly.
@MainActor
final class TeamWallMemory {
    static let shared = TeamWallMemory()

    private var joins: [Int: Set<Int>] = [:]
    private var leaves: [Int: Set<Int>] = [:]

    func expectJoin(companyID: Int, personID: Int) {
        joins[companyID, default: []].insert(personID)
    }

    func expectLeave(companyID: Int, ids: Set<Int>) {
        leaves[companyID, default: []].formUnion(ids)
    }

    func take(companyID: Int) -> (joins: Set<Int>, leaves: Set<Int>) {
        let result = (joins: joins[companyID] ?? [], leaves: leaves[companyID] ?? [])
        joins[companyID] = nil
        leaves[companyID] = nil
        return result
    }
}
