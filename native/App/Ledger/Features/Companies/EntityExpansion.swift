import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct ExpansionSummary: ScreenSummary {
    var title: String
    var current: Int
    var open: [Bool]

    @MainActor static func make(_ e: GameEngine, co: Company) -> ExpansionSummary {
        let chain: Chains.Summary? = e.chainSummary(containing: co.id)
        let franchisee: Bool = !co.value("franchise").isNull
        let franchisor: Bool = e.isFranchisor(companyID: co.id)
        let units: Int = franchisor ? e.franchiseSystem(companyID: co.id)["units"].array.count : 0
        var title: String = "One company, not a chain yet"
        if let chain {
            let n: Int = chain.stores.count
            title = "Chain of \(n) \(n == 1 ? "store" : "stores")"
            if franchisor { title += " \u{00B7} franchisor with \(units) \(units == 1 ? "franchisee" : "franchisees")" }
        } else if franchisee {
            title = "Franchisee of \(co.value("franchise")["brandName"].string)"
        } else if franchisor {
            title = "Franchisor with \(units) \(units == 1 ? "franchisee" : "franchisees")"
        }
        var current: Int = 0
        if chain != nil { current = 1 }
        if franchisor { current = 2 }
        if !Abroad.foreignCountries(e.state).isEmpty { current = 3 }
        return ExpansionSummary(title: title.tidyText, current: current, open: [true, e.levelOpen(.chain), e.levelOpen(.franchise), e.levelOpen(.abroad)])
    }
}

private struct GrowthLadder: View {
    var summary: ExpansionSummary
    @Environment(\.mbMotion) private var motion
    @State private var pulse = false

    private let names: [String] = ["One company", "Chain", "Franchisor", "Abroad"]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<names.count, id: \.self) { (i: Int) in
                if i > 0 {
                    Rectangle().fill(i <= summary.current ? MB.brassHi : MB.hairStrong).frame(height: 2).padding(.top, 10)
                }
                VStack(spacing: MB.Space.xs) {
                    node(i).frame(width: 22, height: 22)
                    Text(names[i]).mbText(.micro, color: i <= summary.current ? MB.ink : MB.inkFaint).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: 64)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Growth: " + names[summary.current])
        .onAppear {
            guard !motion.reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    @ViewBuilder private func node(_ i: Int) -> some View {
        let reached: Bool = i <= summary.current
        let isNext: Bool = i == summary.current + 1 && summary.open[i]
        let locked: Bool = !reached && !summary.open[i]
        ZStack {
            if reached {
                Circle().fill(MB.brassHi).frame(width: 14, height: 14).shadow(color: MB.glowHot, radius: 5)
                if i == summary.current { Circle().strokeBorder(MB.brassHi, lineWidth: 1.5).frame(width: 22, height: 22) }
            } else if locked {
                Circle().fill(MB.inkFaint.opacity(0.3)).frame(width: 14, height: 14)
                MBIconView(.lock, size: 12, color: MB.inkFaint)
            } else {
                Circle().strokeBorder(MB.brass, lineWidth: 1.5).frame(width: 14, height: 14)
                if isNext {
                    Circle().strokeBorder(MB.brassHi, lineWidth: 1).frame(width: 14, height: 14)
                        .scaleEffect(pulse ? 1.6 : 1)
                        .opacity(pulse ? 0 : 0.8)
                }
            }
        }
    }
}

struct EntityExpansionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    let companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let sum: ExpansionSummary? = store.summary("expansion.\(companyID)") { (g: GameEngine) -> ExpansionSummary in ExpansionSummary.make(g, co: co) }
            content(e, co, sum)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company, _ sum: ExpansionSummary?) -> some View {
        let chain: Chains.Summary? = e.chainSummary(containing: co.id)
        let franchisee: Bool = !co.value("franchise").isNull
        let live: Bool = co.status == .open || co.status == .closed
        let relevant: Bool = CompanyChain.isRelevant(co, e)
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            if let sum {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    GrowthLadder(summary: sum)
                    Text(sum.title).mbText(.cardTitle, color: MB.inkBright).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            if relevant && live {
                stage(e, co, chain: chain, franchisee: franchisee)
            } else {
                Text("Not available for this company yet.").mbText(.caption, color: MB.inkFaint)
            }
            EntityAbroadSection(companyID: co.id)
        }
    }

    @ViewBuilder private func stage(_ e: GameEngine, _ co: Company, chain: Chains.Summary?, franchisee: Bool) -> some View {
        if let sum = chain {
            StoreInChainCard(engine: e, company: co, summary: sum)
            FranchisingEntry(companyID: sum.franchisingCompanyID ?? co.id)
        } else if franchisee {
            FranchiseeCard(engine: e, company: co)
        } else {
            GrowIntoChain(engine: e, company: co)
            FranchisingEntry(companyID: co.id)
        }
        Button { MBHaptics.play(.tick); store.push(.suppliers) } label: {
            MBRow(title: "Suppliers and own-company supply", subtitle: "Prices, terms and risks", chevron: true,
                  leading: { MBIconView(.truck, size: 20, color: MB.brass) })
        }
        .buttonStyle(MBRowButtonStyle())
        .padding(.horizontal, MB.Space.l)
        .mbCard()
        .accessibilityIdentifier("expansion-suppliers")
    }
}
