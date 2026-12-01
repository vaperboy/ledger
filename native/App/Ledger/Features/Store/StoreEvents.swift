import SwiftUI
import Simulation

/// The running event: its name with the time left, and its Basic, Premium and Elite boxes with exclusive epic and legendary items.
struct EventBoxesSection: View {
    var boxes: [EventBox]
    var ends: Date?
    var open: (BoxKind) -> Void
    @State private var showInfo = false

    var body: some View {
        if !boxes.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: boxes.first?.setTitle ?? "Event boxes", ends: ends, info: { showInfo = true })
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: 3), spacing: MB.Space.gutter) {
                    ForEach(boxes) { (b: EventBox) in
                        EventBoxTile(box: b) { open(b.kind) }
                            .accessibilityIdentifier("store-event-" + b.kind.rawValue)
                    }
                }
            }
            .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) {
                LootBoxInfoSheet(kind: .eventBasic, others: [.eventPremium, .eventElite])
            }
        }
    }
}

/// One event box: its tier as the title, the event's box picture and the price, edged by its tier.
struct EventBoxTile: View {
    var box: EventBox
    var open: () -> Void

    var body: some View {
        StoreCard(name: box.title, edge: box.tier.edge, flat: true, price: StorePricePill(gold: box.kind.price), action: open) {
            BoxPicture(kind: box.kind, size: 80)
        }
        .accessibilityLabel(box.fullTitle + ", " + StoreText.gold(box.kind.price))
    }
}

extension EventTier {
    /// The edge that tells the tiers apart on the shared event picture: none, silver, gold.
    var edge: Color? {
        switch self {
        case .basic: return nil
        case .premium: return MBRarity.common.vivid
        case .elite: return MBRarity.legendary.vivid
        }
    }
}

// MARK: Opening a bundle

/// A bundle just bought: its boxes are opened one by one from stock.
struct BundleRun: Identifiable {
    let id = UUID()
    var kind: BoxKind
    var total: Int
}

/// Opens a bought bundle box by box with the usual box-opening card ("box 2 of 5"), or skips to a summary of everything won.
/// Each box is opened from stock on the server, so boxes left when the app closes stay in the stock.
struct BundleOpenSequence: View {
    var run: BundleRun
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private let session = StoreSession.shared
    @State private var opened: OpenedBox?
    @State private var won: [BoxResult] = []
    @State private var done = false
    @State private var working = false

    private var count: Int { won.count }
    private var left: Int { max(0, run.total - count) }
    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    var body: some View {
        Group {
            if done {
                summary
            } else if let opened {
                VStack(spacing: Theme.Space.s) {
                    BoxResultCard(opened: opened, paidBoxesAllowed: false, onShort: {}, onNew: { (next: OpenedBox) in take(next) },
                                  onRevealed: { (_: UUID) in session.acknowledgeOpening() })
                    if left > 0 {
                        Button { skip() } label: { Text(working ? "Opening..." : "Skip to results (\(left) more)").frame(maxWidth: .infinity) }
                            .buttonStyle(SecondaryButtonStyle(size: .compact, fullWidth: true))
                            .disabled(working)
                            .accessibilityIdentifier("bundle-skip")
                    }
                }
                .mbSheetTitle("Box \(count) of \(max(run.total, count))")
            } else {
                VStack(spacing: Theme.Space.m) {
                    ProgressView()
                    Text(session.problem ?? "Opening your first box").textStyle(.caption).multilineTextAlignment(.center)
                    if session.problem != nil {
                        Button { close() } label: { Text("Close").frame(maxWidth: .infinity) }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 160)
            }
        }
        .task(id: run.id) { await first() }
    }

    private func first() async {
        guard opened == nil, !done else { return }
        session.acknowledgeOpening()
        if let out = await session.openBoxes(run.kind, count: 1, paidBoxesAllowed: false) { take(OpenedBox(opening: out)) }
    }

    private func take(_ next: OpenedBox) {
        won.append(contentsOf: next.opening.results)
        opened = next
    }

    /// Opens what is left of the bundle in one go (ten at most per call) and shows the haul.
    private func skip() {
        guard !working else { return }
        working = true
        session.acknowledgeOpening()
        Task {
            var todo: Int = min(left, session.state.count(run.kind))
            while todo > 0 {
                guard let out = await session.openBoxes(run.kind, count: min(10, todo), paidBoxesAllowed: false) else { break }
                session.acknowledgeOpening()
                won.append(contentsOf: out.results)
                todo -= out.results.count
            }
            working = false
            done = true
        }
    }

    private var summary: some View {
        let entries: [HaulEntry] = HaulEntry.group(won)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(won.count == 1 ? "1 box opened" : "\(won.count) boxes opened").textStyle(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    ForEach(entries) { (e: HaulEntry) in
                        HStack(spacing: Theme.Space.s) {
                            RewardThumb(item: e.unlockable, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.count > 1 ? "\(e.count)x " + e.title : e.title).textStyle(.body, weight: .semibold).lineLimit(1)
                                Text(e.line).textStyle(.caption, tint: MBRarity(e.rarity).vivid)
                            }
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .frame(maxHeight: 360)
            if session.state.count(run.kind) > 0 {
                Text("\(session.state.count(run.kind)) left in your stock.").textStyle(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle("Everything you won")
        .mbSheetFooter { PopupFooter(cancel: "Back to the Store", action: "Done", onCancel: { close() }, onAction: { close() }) }
    }
}
