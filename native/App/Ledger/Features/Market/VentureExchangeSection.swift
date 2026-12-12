import SwiftUI
import GameCore
import Countries
import Simulation

struct VentureListScreen: ScreenSummary {
    var rows: [VentureRow]
    var pitches: [PitchRow]
    var currency: Currency

    static func make(_ e: GameEngine) -> VentureListScreen {
        VentureListScreen(rows: e.ventureRows, pitches: e.pitchRows, currency: e.homeCurrency)
    }
}

struct VentureExchangeSection: View {
    @Environment(GameStore.self) var store
    var open: (MarketRoute) -> Void
    @State private var pitching = false

    var body: some View {
        if let s = store.summary("venture.rows", { VentureListScreen.make($0) }) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Ventures").mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Button("Pitch a venture") { pitching = true }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("pitch-start")
                }
                if !s.pitches.isEmpty { pitchList(s) }
                if s.rows.isEmpty {
                    Text("No ventures yet. Pitch one, or back a pitch from another player.").mbText(.caption, color: MB.inkSoft)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(s.rows.enumerated()), id: \.element.id) { (pair: (offset: Int, element: VentureRow)) in
                            if pair.offset > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                            row(pair.element, s.currency)
                        }
                    }
                    .mbCard(lift: .flat)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("venture-section")
            .mbSheet(isPresented: $pitching, title: "Pitch a venture", detent: .full) {
                PitchBuilderSheet(open: open) { pitching = false }
            }
        }
    }

    private func pitchList(_ s: VentureListScreen) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Pitches looking for backers").mbText(.caption, color: MB.inkSoft)
            VStack(spacing: 0) {
                ForEach(Array(s.pitches.enumerated()), id: \.element.id) { (pair: (offset: Int, element: PitchRow)) in
                    if pair.offset > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                    pitchRow(pair.element, s.currency)
                }
            }
            .mbCard(lift: .flat)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pitch-list")
    }

    private func pitchRow(_ r: PitchRow, _ currency: Currency) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(.pitch(r.id))
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBRow(title: r.name, subtitle: pitchSubtitle(r, currency), chevron: true) {
                    if r.mineBacked > 0 { Text(currency.short(r.mineBacked)).mbText(.rowFigure, color: MB.ink) }
                }
                if r.phase == .open { MBProgressBar(fraction: r.progress).padding(.horizontal, MB.Space.m).padding(.bottom, MB.Space.xs) }
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("pitch-row-\(r.id)")
    }

    private func pitchSubtitle(_ r: PitchRow, _ currency: Currency) -> String {
        switch r.phase {
        case .open:
            let who = r.isYours ? "Yours" : r.founderName
            return "\(PitchWords.raised(r.raised, r.goal, currency)) \u{00B7} \(PitchWords.weeks(r.weeksLeft)) \u{00B7} \(who)"
        case .converted: return "Became a company \u{00B7} \(r.founderName)"
        case .refunded: return "Ended, everyone was refunded \u{00B7} \(r.founderName)"
        }
    }

    private func row(_ r: VentureRow, _ currency: Currency) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(.venture(r.id))
        } label: {
            MBRow(title: r.name, subtitle: subtitle(r, currency), chevron: true) {
                if r.mineShares > 0 { Text(percent(r.minePercent)).mbText(.rowFigure, color: MB.ink) }
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("venture-row-\(r.id)")
    }

    private func subtitle(_ r: VentureRow, _ currency: Currency) -> String {
        let owners = r.ownerCount == 1 ? "1 owner" : "\(r.ownerCount) owners"
        let closing = r.closing ? " \u{00B7} closing" : ""
        return "\(VentureFormat.price(r.pricePerShare, currency)) a share \u{00B7} \(owners)\(closing)"
    }

    private func percent(_ v: Double) -> String { NumberStyle.home.percentPoints(v, decimals: 1) }
}

enum VentureFormat {
    static func price(_ value: Double, _ currency: Currency) -> String { MBMoneyFormat.price(value, currency).text }
}
