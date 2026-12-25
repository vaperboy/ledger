import SwiftUI
import GameCore
import Property
import Simulation

struct FundingPledgeScreen: View {
    var model: FundingModel
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss
    @State private var picked = 0

    private static let quick: [Int] = [10_000, 100_000, 500_000, 5_000_000]
    private var look: PlayerLook { FundingLook.current }

    var body: some View {
        LookPage(title: "Your pledge", detail: model.funding?.label ?? "") {
            if let f = model.funding, f.takesPledges {
                content(f)
            } else {
                BuildNote(text: "This project is no longer collecting.")
            }
        }
        .accessibilityIdentifier("funding-pledge-page")
    }

    private func money(_ v: Int) -> String { store.amount(Double(v)) }

    private func amount(_ f: CityFunding) -> Int {
        min(max(picked > 0 ? picked : f.smallestPledge, f.smallestPledge), f.remaining)
    }

    private func content(_ f: CityFunding) -> some View {
        let chosen: Int = amount(f)
        let step: Int = max(1, f.smallestPledge)
        let cash: Double = store.engine?.state.cash ?? 0
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            FundingHeading(title: f.label, detail: "Smallest pledge \(money(f.smallestPledge)). \(money(f.remaining)) still needed.")
            VStack(spacing: MB.Space.s) {
                HStack {
                    stepButton(.minus, "Less", "funding-less") { picked = max(f.smallestPledge, chosen - step) }
                    Spacer(minLength: MB.Space.s)
                    VStack(spacing: 0) {
                        Text(money(chosen)).mbText(.heroFigure, color: look.ink)
                        Text("your pledge").mbText(.caption, color: look.soft)
                    }
                    Spacer(minLength: MB.Space.s)
                    stepButton(.plus, "More", "funding-more") { picked = min(f.remaining, chosen + step) }
                }
                HStack {
                    Text(money(f.smallestPledge)).mbText(.caption, color: look.soft)
                    Spacer(minLength: MB.Space.s)
                    Text(money(f.remaining)).mbText(.caption, color: look.soft)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: MB.Space.xs) { chips(f, chosen) }
                    VStack(spacing: MB.Space.xs) { chips(f, chosen) }
                }
            }
            .padding(MB.Space.m)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            gains(f, chosen: chosen, cash: cash)
            FundingButton(label: "Pledge \(money(chosen))", id: "funding-pledge") {
                Task { if await model.pledge(chosen, online: online, store: store) { dismiss() } }
            }
            .disabled(model.busy || Double(chosen) > cash || !f.accepts(chosen))
            if Double(chosen) > cash { BuildNote(text: "You do not have enough money for this.", color: look.loss) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stepButton(_ icon: MBIcon, _ label: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.m, color: look.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(look.tile))
                .contentShape(Circle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.94))
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func chips(_ f: CityFunding, _ chosen: Int) -> some View {
        ForEach(Self.quick.filter { f.accepts($0) }, id: \.self) { (value: Int) in
            Button {
                MBHaptics.play(.select)
                picked = value
            } label: {
                Text(value.formatted())
                    .mbText(.buttonS, color: chosen == value ? look.buttonInk : look.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .background(Capsule().fill(chosen == value ? look.button : look.tile))
            }
            .buttonStyle(MBPressStyle())
            .accessibilityAddTraits(chosen == value ? .isSelected : [])
            .accessibilityIdentifier("funding-quick-\(value)")
        }
    }

    private func gains(_ f: CityFunding, chosen: Int, cash: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FundingSection(title: "You get")
            if f.owned {
                FundingRow(title: "A loan, not a gift", detail: "Paid back first when the place is sold") { FundingIcon(icon: .exchange) }
            } else {
                if let badge = model.badge, let tier = badge.tier(total: badge.given + chosen), let from = badge.threshold(tier) {
                    FundingRow(title: "\(FundingWords.funderTitle(tier)) badge", detail: "On your profile, from \(money(from)) in total") { FunderMedal(tier: tier, size: 40) }
                }
                FundingRow(title: "Your name on the plaque", detail: "Names stand in order of share") { FundingIcon(icon: .document) }
                FundingRow(title: "No money back later", detail: "A gift for looks. It never earns you anything.") { FundingIcon(icon: .close) }
            }
            FundingRow(title: "Refund if it stops", detail: "All of it, if cancelled or not filled in time") { FundingIcon(icon: .exchange) }
            FundingRow(title: "In your bank after", detail: "The money is held from today", value: store.compact(max(0, cash - Double(chosen))), ruled: false) {
                FundingIcon(icon: .tag)
            }
        }
    }
}
