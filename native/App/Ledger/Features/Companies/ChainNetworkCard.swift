import SwiftUI
import GameCore
import Simulation

struct ChainNetworkCard: View {
    @Environment(GameStore.self) var store
    let chainID: Int
    var onTap: (() -> Void)? = nil

    var body: some View {
        if let e = store.engine, let chain = e.chainSummaries.first(where: { (c: Chains.Summary) -> Bool in c.id == chainID }) {
            let live: [Chains.StoreLine] = chain.stores.filter { (s: Chains.StoreLine) -> Bool in s.status.isLive }
            Button { onTap?() } label: {
                ZStack {
                    GeometryReader { (g: GeometryProxy) in
                        let r: CGFloat = min(g.size.width, g.size.height) * 0.32
                        ZStack {
                            ForEach(Array(live.enumerated()), id: \.element.id) { (n: Int, s: Chains.StoreLine) in
                                let a: Double = Double(n) / Double(max(1, live.count)) * 2 * .pi - .pi / 2
                                Path { (p: inout Path) in
                                    p.move(to: CGPoint(x: g.size.width / 2, y: g.size.height / 2))
                                    p.addLine(to: CGPoint(x: g.size.width / 2 + r * CGFloat(cos(a)), y: g.size.height / 2 + r * CGFloat(sin(a))))
                                }
                                .stroke(MB.hair, lineWidth: MB.Stroke.hair)
                                MBCrestWell(art: EmpireArt.company(s.id, in: e), size: .s44, label: s.name)
                                    .position(x: g.size.width / 2 + r * CGFloat(cos(a)), y: g.size.height / 2 + r * CGFloat(sin(a)))
                            }
                            MBCrestWell(art: EmpireArt.company(live.first?.id ?? 0, in: e), size: .s78, label: chain.name)
                                .position(x: g.size.width / 2, y: g.size.height / 2)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(1 / 0.7, contentMode: .fit)
                .mbCard()
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("\(chain.name) network, \(live.count) stores")
        }
    }
}
