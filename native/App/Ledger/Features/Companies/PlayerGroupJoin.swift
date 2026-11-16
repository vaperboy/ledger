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
    @EnvironmentObject var store: GameStore
    var choice: AssociationChoice
    var done: (String?) -> Void
    @State private var working: Bool = false

    var body: some View {
        if let e = store.engine, let co = e.state.company(choice.companyID) {
            let cur: Currency = e.currency(for: co)
            let lines: [String] = choice.join ? joinLines(e, co, cur) : leaveLines(e)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(choice.club.name).popupText(.subtitle)
                VStack(alignment: .leading, spacing: PopupSpace.row) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { (_: Int, l: String) in
                        Text("· " + l).popupText(.body)
                    }
                    if working { ProgressView().tint(Theme.inkSoft) }
                }
            }
            .centerSheetTitle(choice.join ? "If you join, this will happen" : "If you leave, this will happen")
            .popupFooter {
                PopupFooter(cancel: "Not now", action: choice.join ? "Join \(choice.club.name)" : "Leave the group", tone: choice.join ? .normal : .destructive,
                            onCancel: { done(nil) }, onAction: { act(e, co) }, cancelID: "assoc-cancel", actionID: "assoc-confirm")
            }
        }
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

    /// The server records the membership first, so a refusal there leaves the company untouched; if the game then refuses, the server's record is undone.
    private func act(_ e: GameEngine, _ co: Company) {
        guard !working else { return }
        working = true
        let id: Int = choice.companyID, club: AssociationClub = choice.club, trade: String = e.tradeName(co), level: Int = e.playerLevel.level
        let city: String = e.cityName(co), region: String = co.countryCode, key: String = "\(id)"
        let join: Bool = choice.join
        Task { @MainActor in
            let hub: AssociationStore = AssociationStore.shared
            defer { working = false }
            if join {
                do { try await hub.service.enterGroup(club, companyKey: key, trade: trade, city: city, region: region) } catch {
                    done(AssociationWireText.text(error))
                    return
                }
                let members: Int = hub.pooledMembers(of: club, includingYou: true)
                let result: JoinResult? = store.act { (g: inout GameEngine) -> JoinResult in
                    var r: JoinResult = .joined
                    g.update { s, _, _ in r = TradeAssociations.join(&s, companyID: id, club: club, members: members, tradeName: trade, playerLevel: level) }
                    return r
                }
                if case .refused(let why)? = result {
                    try? await hub.service.exitGroup(companyKey: key)
                    done(why)
                } else {
                    done(nil)
                }
            } else {
                do { try await hub.service.exitGroup(companyKey: key) } catch {
                    done(AssociationWireText.text(error))
                    return
                }
                _ = store.act { (g: inout GameEngine) in g.update { s, _, _ in TradeAssociations.leave(&s, companyID: id) } }
                done(nil)
            }
        }
    }
}
