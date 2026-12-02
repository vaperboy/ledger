import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

/// Which company joins or leaves which group, shown with its consequences before anything is booked.
struct AssociationChoice: Identifiable, Equatable {
    var club: AssociationClub
    var companyID: Int
    var join: Bool
    var id: String { club.id + ".\(companyID)" + (join ? ".join" : ".leave") }
}

struct AssociationConsequencePopup: View {
    @Environment(GameStore.self) var store
    var choice: AssociationChoice
    var done: (String?) -> Void
    @State private var working: Bool = false

    var body: some View {
        if let e = store.engine, let co = e.state.company(choice.companyID) {
            let cur: Currency = e.currency(for: co)
            let lines: [String] = choice.join ? joinLines(e, co, cur) : leaveLines(e)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(choice.club.name).mbText(.cardTitle)
                MBRowStack {
                    ForEach(Array(lines.enumerated()), id: \.offset) { (_: Int, l: String) in
                        MBRow(title: l, leading: { Circle().fill(Self.isCost(l) ? MB.caution : MB.gain).frame(width: 6, height: 6) })
                    }
                }
            }
            .mbSheetTitle(choice.join ? "If you join, this will happen" : "If you leave, this will happen")
            .mbSheetFooter {
                VStack(spacing: MB.Space.s) {
                    if choice.join {
                        Button { Task { await joinNow(e, co) } } label: { Text("Join \(choice.club.name)").frame(maxWidth: .infinity) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                            .environment(\.mbButtonLoading, working)
                            .disabled(working)
                            .accessibilityIdentifier("assoc-confirm")
                    } else {
                        MBHoldButton(title: "Hold to leave", doneTitle: "Left", tone: .danger, awaits: true) { await leaveNow(e, co) }
                    }
                    Button("Not now") { done(nil) }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel, textOnly: true))
                        .accessibilityIdentifier("assoc-cancel")
                }
            }
        }
    }

    private static func isCost(_ line: String) -> Bool {
        let l: String = line.lowercased()
        if l.contains("no dues") || l.contains("no fine") { return false }
        return ["dues", "fine", "removal", "removed", "taken", "cost", "pay", "lose", "no longer", "warning"].contains { l.contains($0) }
    }

    private func joinLines(_ e: GameEngine, _ co: Company, _ cur: Currency) -> [String] {
        let members: Int = AssociationStore.shared.pooledMembers(of: choice.club, includingYou: true)
        var lines: [String] = TradeAssociations.joinPreview(choice.club, members: members, standing: AssociationStanding(co))
        lines[0] = choice.club.monthlyFee > 0
            ? "The first dues, \(cur.tidyShort(choice.club.monthlyFee)), are taken from \(co.name) now, then every fourth week."
            : "There are no dues."
        return lines
    }

    private func leaveLines(_ e: GameEngine) -> [String] {
        guard let m = TradeAssociations.membership(e.state, companyID: choice.companyID) else { return [] }
        return TradeAssociations.leavePreview(m)
    }

    private func joinNow(_ e: GameEngine, _ co: Company) async {
        guard !working else { return }
        working = true
        defer { working = false }
        let why: String? = await perform(e, co)
        if let why { MBHaptics.play(.refuse); done(why); return }
        MBHaptics.play(.stamp)
        MBSound.play(.stamp)
        store.show("Joined \(choice.club.name).", tone: "good")
        done(nil)
    }

    private func leaveNow(_ e: GameEngine, _ co: Company) async -> Bool {
        let why: String? = await perform(e, co)
        if let why { MBHaptics.play(.refuse); done(why); return false }
        MBHaptics.play(.personLeave)
        store.show("Left \(choice.club.name).", tone: "good")
        done(nil)
        return true
    }

    private func perform(_ e: GameEngine, _ co: Company) async -> String? {
        let id: Int = choice.companyID, club: AssociationClub = choice.club, trade: String = e.tradeName(co), level: Int = e.playerLevel.level
        let city: String = e.cityName(co), region: String = co.countryCode, key: String = "\(id)"
        let hub: AssociationStore = AssociationStore.shared
        if choice.join {
            do { try await hub.service.enterGroup(club, companyKey: key, trade: trade, city: city, region: region) } catch { return AssociationWireText.text(error) }
            let members: Int = hub.pooledMembers(of: club, includingYou: true)
            let result: JoinResult? = store.act { (g: inout GameEngine) -> JoinResult in
                var r: JoinResult = .joined
                g.update { s, _, _ in r = TradeAssociations.join(&s, companyID: id, club: club, members: members, tradeName: trade, playerLevel: level) }
                return r
            }
            if case .refused(let why)? = result {
                try? await hub.service.exitGroup(companyKey: key)
                return why
            }
            return nil
        }
        do { try await hub.service.exitGroup(companyKey: key) } catch { return AssociationWireText.text(error) }
        _ = store.act { (g: inout GameEngine) in g.update { s, _, _ in TradeAssociations.leave(&s, companyID: id) } }
        return nil
    }
}
