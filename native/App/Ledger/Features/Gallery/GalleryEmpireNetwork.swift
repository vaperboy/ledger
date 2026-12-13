#if DEBUG
import SwiftUI

@MainActor enum GalleryEmpireNetwork {
    static let entries: [GalleryEntry] = [
        GalleryEntry(id: "gallery-empire-network-drop", title: "New store on the map (sample)", note: "A sixth store drops in", changesGame: false,
                     run: { s, _ in s.selectTab(.group); s.push(.galleryEmpire("network-drop")) }),
        GalleryEntry(id: "gallery-empire-network-ripple", title: "Rule ripple (sample)", note: "A ring runs from the head office", changesGame: false,
                     run: { s, _ in s.selectTab(.group); s.push(.galleryEmpire("network-ripple")) }),
        GalleryEntry(id: "gallery-empire-network-shipments", title: "Shipments (sample)", note: "Deliveries run along the lines", changesGame: false,
                     run: { s, _ in s.selectTab(.group); s.push(.galleryEmpire("network-shipments")) }),
    ]

    @ViewBuilder static func sample(_ id: String) -> some View {
        GalleryNetworkStage(sampleID: id)
    }

    static func fixture(stores: Int, suppliers: Int, caution: Set<Int> = [], settingUp: Set<Int> = []) -> MBNetworkMapSummary {
        let profits: [Double] = [4200, 3100, 2600, 1800, 900, -400, 300, 1200]
        let cities = ["Soho", "Leeds", "Bath", "York", "Hove", "Derby", "Ely", "Kent"]
        var nodes: [MBNetworkMapSummary.Node] = [
            MBNetworkMapSummary.Node(id: "head", kind: .head, label: "Alex Coffee", detail: "Head office", profit: 0, radius: 11, losing: false,
                                     settingUp: false, caution: false, companyID: nil, crest: EmpireArt.trade("cafe")),
        ]
        var links: [MBNetworkMapSummary.Link] = []
        let ranked = (0..<stores).sorted { profits[$0 % profits.count] > profits[$1 % profits.count] }
        for i in 0..<stores {
            let id = "loc:\(i)"
            let profit = profits[i % profits.count]
            let rank = ranked.firstIndex(of: i) ?? 0
            nodes.append(MBNetworkMapSummary.Node(id: id, kind: .location, label: "Alex Coffee \(cities[i % cities.count])",
                                                  detail: "\(cities[i % cities.count]) · \(Int(profit))/mo", profit: profit,
                                                  radius: MBNetworkMapSummary.radius(rank: rank, of: stores), losing: profit < 0,
                                                  settingUp: settingUp.contains(i), caution: caution.contains(i), companyID: nil, crest: nil))
            links.append(MBNetworkMapSummary.Link(id: "head>\(id)", from: id, to: "head", flow: .toHead, held: false))
        }
        for j in 0..<suppliers {
            let sid = "sup:Supplier \(j)"
            nodes.append(MBNetworkMapSummary.Node(id: sid, kind: .supplier, label: "Supplier \(j)", detail: "", profit: 0, radius: 4, losing: false,
                                                  settingUp: false, caution: false, companyID: nil, crest: nil))
            for k in stride(from: j, to: stores, by: max(1, suppliers)) {
                links.append(MBNetworkMapSummary.Link(id: "\(sid)>loc:\(k)", from: sid, to: "loc:\(k)", flow: .toNode, held: false))
            }
        }
        return MBNetworkMapSummary(nodes: nodes, links: links, positions: [:], spoken: "Chain map, \(stores) locations, \(suppliers) suppliers")
    }
}

private struct GalleryNetworkStage: View {
    var sampleID: String
    @State private var summary: MBNetworkMapSummary = .empty
    @State private var fresh: Set<String> = []
    @State private var ripple = 0
    @State private var played = false

    private var base: MBNetworkMapSummary {
        switch sampleID {
        case "network-drop": return GalleryEmpireNetwork.fixture(stores: played ? 6 : 5, suppliers: 0, settingUp: played ? [5] : [])
        case "network-ripple": return GalleryEmpireNetwork.fixture(stores: 6, suppliers: 0, caution: [1, 4])
        default: return GalleryEmpireNetwork.fixture(stores: 6, suppliers: 3)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if summary.positions.isEmpty {
                MBSkeletonCard(kind: .wide)
            } else {
                MBNetworkMap(summary: summary, fresh: fresh, ripple: ripple) { _ in }
                    .equatable()
                    .padding(MB.Space.m)
                    .mbCard(lift: .flat)
            }
            if sampleID != "network-shipments" {
                Button("Play") { play() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MB.Space.page)
        .task(id: played) { await solve() }
    }

    private func play() {
        if sampleID == "network-drop" {
            played.toggle()
        } else {
            ripple += 1
        }
    }

    private func solve() async {
        let map = base
        let nodes = map.nodes
        let links = map.links
        let solved = await Task.detached(priority: .userInitiated) { MBNetworkLayout.solve(nodes: nodes, links: links, seed: 7) }.value
        let before = Set(summary.nodes.map(\.id))
        var placed = map
        placed.positions = solved
        let arrived = summary.nodes.isEmpty ? [] : Set(nodes.map(\.id)).subtracting(before)
        withAnimation(MBMotion.enter) { summary = placed }
        guard !arrived.isEmpty else { return }
        fresh = arrived
        try? await Task.sleep(for: .milliseconds(1200))
        fresh = []
    }
}
#endif
