import SwiftUI
import Businesses
import Simulation

enum EmpireArt {
    static func trade(_ id: String) -> MBArtKey {
        .file(id.hasPrefix("trade.") ? id : "trade.\(id)")
    }

    static func company(_ id: Int, in e: GameEngine) -> MBArtKey? {
        e.chainSummary(containing: id).map { trade($0.tradeID) }
    }
}

struct ChainMapSummary: ScreenSummary {
    struct StoreInfo: Equatable, Sendable {
        var name: String
        var detail: String
        var tradeID: String
        var staff: Int
        var settingUp: Bool
        var losing: Bool
    }

    var map: MBNetworkMapSummary
    var stores: [String: StoreInfo]
    var served: [String: [String]]

    static func make(_ e: GameEngine, chainID: Int) -> ChainMapSummary {
        guard let sum = e.chainSummary(id: chainID) else { return ChainMapSummary(map: .empty, stores: [:], served: [:]) }
        let cautionIDs: Set<Int> = Set((e.chainTrade(chainID: chainID)?.knobs ?? []).flatMap { knob in
            e.chainKnobExceptions(chainID: chainID, knob: knob.id).map(\.storeID)
        })
        let ranked = sum.stores.sorted { $0.profit != $1.profit ? $0.profit > $1.profit : $0.id < $1.id }
        var radius: [Int: CGFloat] = [:]
        for (r, s) in ranked.enumerated() { radius[s.id] = MBNetworkMapSummary.radius(rank: r, of: ranked.count) }
        var nodes: [MBNetworkMapSummary.Node] = []
        var links: [MBNetworkMapSummary.Link] = []
        var infos: [String: StoreInfo] = [:]
        nodes.append(MBNetworkMapSummary.Node(
            id: "head", kind: .head, label: sum.name, detail: "Head office", profit: sum.profit, radius: 11, losing: false,
            settingUp: false, caution: false, companyID: sum.stores.first?.id, crest: sum.stores.first.flatMap { EmpireArt.company($0.id, in: e) }
        ))
        for s in sum.stores {
            let id = "loc:\(s.id)"
            let detail = "\(s.cityName) · \(Int(s.profit.rounded()).formatted())/mo"
            nodes.append(MBNetworkMapSummary.Node(
                id: id, kind: .location, label: s.name, detail: detail, profit: s.profit, radius: radius[s.id] ?? 6, losing: s.profit < 0,
                settingUp: s.status == .setup, caution: cautionIDs.contains(s.id), companyID: s.id, crest: nil
            ))
            links.append(MBNetworkMapSummary.Link(id: "head>\(id)", from: id, to: "head", flow: .toHead, held: false))
            infos[id] = StoreInfo(name: s.name, detail: detail, tradeID: sum.tradeID, staff: s.staff, settingUp: s.status == .setup, losing: s.profit < 0)
        }
        var users: [String: [Int]] = [:]
        var held: Set<String> = []
        for s in sum.stores where s.status != .setup {
            let late = e.shipmentsOnTheWay(companyID: s.id).filter { $0.delayedWeeks > 0 }.map(\.supplier)
            for provider in Set(e.supplierCurrentProviders(companyID: s.id).map(\.provider)) {
                users[provider, default: []].append(s.id)
                if late.contains(provider) { held.insert("sup:\(provider)>loc:\(s.id)") }
            }
        }
        let top = users.sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.key < $1.key }.prefix(8)
        var served: [String: [String]] = [:]
        for (provider, ids) in top {
            let sid = "sup:\(provider)"
            nodes.append(MBNetworkMapSummary.Node(
                id: sid, kind: .supplier, label: provider, detail: "Serves \(ids.count) of \(sum.stores.count) stores", profit: 0, radius: 4,
                losing: false, settingUp: false, caution: false, companyID: nil, crest: nil
            ))
            for id in ids.sorted() {
                let lid = "\(sid)>loc:\(id)"
                links.append(MBNetworkMapSummary.Link(id: lid, from: sid, to: "loc:\(id)", flow: .toNode, held: held.contains(lid)))
                served[sid, default: []].append("loc:\(id)")
            }
        }
        let suppliers = top.count
        let spoken = "Chain map, \(sum.stores.count) locations, \(suppliers) suppliers"
        return ChainMapSummary(map: MBNetworkMapSummary(nodes: nodes, links: links, positions: [:], spoken: spoken), stores: infos, served: served)
    }
}

struct ChainNetworkCard: View {
    @Environment(GameStore.self) private var store
    var chainID: Int
    var ripple: Int = 0
    var compact = false

    @State private var positions: [String: CGPoint] = [:]
    @State private var layoutKey = ""
    @State private var previousIDs: Set<String>?
    @State private var fresh: Set<String> = []
    @State private var picked: MBNetworkMapSummary.Node?

    private var data: ChainMapSummary? { store.summary("chainMap.\(chainID)") { e in ChainMapSummary.make(e, chainID: chainID) } }

    private var key: String { (data?.map.nodes.map(\.id).sorted() ?? []).joined(separator: "|") }

    var body: some View {
        Group {
            if let data, !data.map.nodes.isEmpty, layoutKey == key, !positions.isEmpty {
                MBNetworkMap(summary: placed(data.map), fresh: fresh, ripple: ripple, heightRatio: compact ? 0.5 : 0.7) { picked = $0 }
                    .equatable()
            } else {
                MBSkeletonCard(kind: .wide)
            }
        }
        .mbCard(lift: .flat)
        .task(id: key) { await relayout() }
        .mbSheet(item: $picked, title: picked?.label ?? "") { node in
            sheet(node)
        }
    }

    private func placed(_ map: MBNetworkMapSummary) -> MBNetworkMapSummary {
        var copy = map
        copy.positions = positions
        return copy
    }

    private func relayout() async {
        guard let data, !data.map.nodes.isEmpty else { return }
        let nodes = data.map.nodes
        let links = data.map.links
        let seed = chainID
        let solved = await Task.detached(priority: .userInitiated) { MBNetworkLayout.solve(nodes: nodes, links: links, seed: seed) }.value
        guard !Task.isCancelled else { return }
        let ids = Set(nodes.map(\.id))
        let arrived = previousIDs.map { ids.subtracting($0) } ?? []
        withAnimation(MBMotion.enter) {
            positions = solved
            layoutKey = key
        }
        previousIDs = ids
        guard !arrived.isEmpty else { return }
        fresh = arrived
        try? await Task.sleep(for: .milliseconds(1200))
        fresh = fresh.subtracting(arrived)
    }

    @ViewBuilder
    private func sheet(_ node: MBNetworkMapSummary.Node) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if node.kind == .supplier {
                let ids = data?.served[node.id] ?? []
                ForEach(ids, id: \.self) { id in
                    if let info = data?.stores[id] {
                        MBRow(title: info.name, subtitle: info.detail)
                    }
                }
            } else {
                let info = data?.stores[node.id]
                HStack(spacing: MB.Space.m) {
                    MBCrestWell(art: node.crest ?? info.map { EmpireArt.trade($0.tradeID) }, size: .s44, label: node.label)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(node.label).mbText(.name, color: MB.ink)
                        Text(node.detail).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: 0)
                    if let info {
                        MBRingGauge(value: Double(info.staff) / 44, label: "Staff", tone: .brass, size: .s44, centreText: "\(info.staff)")
                    }
                }
                if let info {
                    MBStatusPill(text: info.settingUp ? "Setting up" : (info.losing ? "Losing money" : "Open"), state: info.settingUp ? .tight : (info.losing ? .bad : .ok))
                }
                if let id = node.companyID {
                    Button("Open the store") {
                        picked = nil
                        store.openCompany(id)
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
