import SwiftUI
import GameCore
import Businesses
import Simulation

struct TeamThankYous: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    static func waiting(_ e: GameEngine, _ companyID: Int) -> [MarketEvent] {
        guard let co = e.state.company(companyID) else { return [] }
        let staff: Set<Int> = Set(e.state.staff(of: co).map { $0.id })
        return e.marketEvents(limit: 60).filter { (m: MarketEvent) -> Bool in
            m.kind == .recognition && !m.acknowledged && m.employeeID.map { staff.contains($0) } == true
        }
    }

    var body: some View {
        let events: [MarketEvent] = store.engine.map { Self.waiting($0, companyID) } ?? []
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Worth a thank-you").mbText(.overline, color: MB.inkSoft)
                ForEach(events.prefix(3)) { (m: MarketEvent) in
                    HStack(spacing: MB.Space.m) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(m.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                            Text(m.consequence.isEmpty ? m.detail : m.consequence).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: MB.Space.s)
                        Button("Say thanks") { thank(m.id) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .accessibilityIdentifier("team-thank-\(m.id)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("team-thank-yous")
        }
    }

    private func thank(_ eventID: Int) {
        _ = store.settle(store.act { (e: inout GameEngine) -> SettingResult in e.acknowledgeRecognition(eventID: eventID) },
                         "Thanked. Their mood stays up for 13 weeks.", tone: "good")
    }
}
