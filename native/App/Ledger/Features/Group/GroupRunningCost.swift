import SwiftUI
import GameCore
import LateGame
import Simulation

struct GroupCostCurve: View {
    var companies: Int
    let look: PlayerLook

    var body: some View {
        let points: [(Int, Double)] = [1, 10, 20, 60].map { (n: Int) in (n, GroupCostRule.rate(companies: n)) }
        let most: Double = max(0.0001, points.map(\.1).max() ?? 0)
        let here: Double = GroupCostRule.rate(companies: companies)
        VStack(spacing: MB.Space.xxs) {
            GeometryReader { (geo: GeometryProxy) in
                let place: (Int, Double) -> CGPoint = { (n: Int, rate: Double) -> CGPoint in
                    CGPoint(x: geo.size.width * Double(min(60, n) - 1) / 59, y: geo.size.height * (1 - rate / most))
                }
                Path { (path: inout Path) in
                    path.move(to: place(points[0].0, points[0].1))
                    for p in points.dropFirst() { path.addLine(to: place(p.0, p.1)) }
                }
                .stroke(look.accent, lineWidth: 3)
                Circle().fill(look.ink).frame(width: 12, height: 12).position(place(companies, here))
            }
            .frame(height: 56)
            HStack {
                Text("10 companies, 0\u{2009}%")
                Spacer()
                Text("20, 2\u{2009}%")
                Spacer()
                Text("60, 6\u{2009}% at most")
            }
            .mbText(.caption, color: look.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You have \(companies) companies")
    }
}

struct GroupRunningCostCard: View {
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    var body: some View {
        if let engine = store.engine {
            let cost: GroupCostRead = engine.groupCost
            if cost.companies > cost.freeCompanies {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("A group this big costs \(percent(cost.fullRate)) more to run.").mbText(.name, color: look.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(today(cost)).mbText(.caption, color: look.ink).fixedSize(horizontal: false, vertical: true)
                    GroupCostCurve(companies: cost.companies, look: look)
                    BuildLine(label: "Buy another company", value: "Your extra cost would become " + percent(cost.rateWithOneMore), ruled: false)
                }
                .padding(MB.Space.page)
                .mbCard()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("group-running-cost")
            }
        }
    }

    private func percent(_ rate: Double) -> String {
        (rate * 100).formatted(.number.precision(.fractionLength(0...1))) + "\u{2009}%"
    }

    private func today(_ cost: GroupCostRead) -> String {
        let money: String = "about " + store.compact(cost.weeklyExtra) + " a week."
        guard cost.phaseDaysLeft > 0 else { return "Today that is " + money }
        let days: Int = LateTuning.bundled.group.phaseDays
        return "It starts gently: day \(days - cost.phaseDaysLeft) of \(days), so today it is \(percent(cost.rate)), \(money)"
    }
}
