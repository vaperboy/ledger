#if DEBUG
import SwiftUI

extension GalleryCatalog {
    static var stage8c: GallerySection {
        GallerySection(id: "stage8c", title: "Market and World", entries: [
            screen8c("gallery-8c-market", "Market", "app:market"),
            screen8c("gallery-8c-world", "World", "world:overview"),
            screen8c("gallery-8c-election", "Election", "world:election"),
            screen8c("gallery-8c-president", "President", "world:president"),
            screen8c("gallery-8c-donate", "Donate", "world:donate"),
            screen8c("gallery-8c-record", "Record", "world:record"),
            screen8c("gallery-8c-shadow", "Shadow", "world:shadow"),
            view8c("gallery-8c-ticker", "Ticker", "Five prices running; a button changes one.") { GalleryTickerHost() },
            view8c("gallery-8c-decree", "Decree", "New rates signed and sealed.") { GalleryDecreeHost() },
            view8c("gallery-8c-ballot", "Ballot fold", "A ballot slip folding into the box.") { GalleryBallotHost() },
            view8c("gallery-8c-gift", "Gift travel", "A gift travelling to a friend's avatar.") { GalleryGiftHost() },
            GalleryEntry(id: "gallery-8c-listed", title: "Listed moment", note: "A company listed on the exchange.", changesGame: false, run: { s, _ in
                s.events.post(MBEvent(id: "listed.sample", level: .moment, family: .dealSigned, title: "Listed", text: "Hughes Ltd is on the players' exchange.",
                                      amount: 480_000, seal: "Listed", painting: "moment.listed"))
            }),
            view8c("gallery-8c-bell", "Closing bell", "Five share rows settling after the close.") { GalleryBellHost() },
        ])
    }

    private static func screen8c(_ id: String, _ title: String, _ route: String) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: "Opens this screen.", changesGame: false, run: { s, ent in
            _ = TestHookRunner.open(route, store: s, ent: ent)
        })
    }

    private static func view8c<V: View>(_ id: String, _ title: String, _ note: String, @ViewBuilder _ make: @escaping () -> V) -> GalleryEntry {
        GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { s, ent in
            GalleryViewPresenter.present(make().frame(maxWidth: .infinity, maxHeight: .infinity).background(MB.scrim), store: s, ent: ent)
        })
    }
}

private struct GalleryTickerHost: View {
    @State private var prices: [Double] = [1_204.5, 88.2, 310.0, 42.75, 9_860.0]

    private var items: [MBTickerItem] {
        let names: [String] = ["World Index", "Energy", "Metals", "Grain", "Shipping"]
        return names.indices.map { (i: Int) -> MBTickerItem in
            MBTickerItem(id: names[i], label: names[i], value: prices[i], currency: MBSample.currency, unit: "", decimals: 2,
                         change: i % 2 == 0 ? 0.012 : -0.008, headline: nil)
        }
    }

    var body: some View {
        VStack(spacing: MB.Space.l) {
            MBTicker(items: items, onTap: { _ in }).frame(width: 340, height: 32)
            Button("Change a price") { prices[0] += 17.25 }.buttonStyle(MBSecondaryButtonStyle(size: .regular))
        }
    }
}

private struct GalleryDecreeHost: View {
    @State private var signed = false
    @State private var trim: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBStatusPill(text: "Decree", state: .mark)
            Text("New tax rates").mbText(.cardTitle)
            Text("Transfer tax 2.0% \u{2192} 3.0%").mbText(.body)
            Text("Gains tax 1.5% unchanged").mbText(.body, color: MB.inkSoft)
            GallerySignature().trim(from: 0, to: trim).stroke(MB.brassHi, lineWidth: 1.8).frame(width: 200, height: 40)
            HStack { Spacer(); if signed { MBSeal(text: "Signed") } }.frame(height: 44)
        }
        .padding(MB.Space.l)
        .mbGlassCard()
        .padding(.horizontal, MB.Space.page)
        .task {
            withAnimation(MBMotion.timed(.easeInOut, MBMotion.long)) { trim = 1 }
            try? await Task.sleep(for: .milliseconds(1_000))
            withAnimation(MBMotion.timed(.easeOut, MBMotion.quick)) { signed = true }
        }
    }
}

private struct GallerySignature: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY * 0.7))
        p.addCurve(to: CGPoint(x: r.midX, y: r.midY), control1: CGPoint(x: r.width * 0.15, y: r.minY), control2: CGPoint(x: r.width * 0.3, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.height * 0.3), control1: CGPoint(x: r.width * 0.65, y: r.minY), control2: CGPoint(x: r.width * 0.8, y: r.maxY))
        return p
    }
}

private struct GalleryBallotHost: View {
    @State private var phase = 0

    var body: some View {
        ZStack {
            VStack(spacing: MB.Space.m) {
                MBIconView(.ballotBox, size: MB.Icon.l, color: MB.brassHi).frame(width: 64, height: 64).mbFixedWell()
                Text("Ballot box").mbText(.caption, color: MB.inkSoft)
            }
            if phase == 1 || phase == 2 {
                VStack(spacing: MB.Space.xs) {
                    Text("Alex Hughes").mbText(.cardTitle)
                    Text("\u{2715}").mbText(.cardTitle, color: MB.brassHi)
                }
                .frame(width: 240, height: 96).mbCard(lift: .flat)
                .scaleEffect(x: 1, y: phase == 2 ? 0.5 : 1, anchor: .top)
                .transition(.opacity)
            }
        }
        .task {
            withAnimation(MBMotion.timed(.easeOut, MBMotion.quick)) { phase = 1 }
            try? await Task.sleep(for: .milliseconds(1_250))
            withAnimation(MBMotion.timed(.easeIn, MBMotion.short)) { phase = 2 }
            try? await Task.sleep(for: .milliseconds(320))
            withAnimation(MBMotion.timed(.easeIn, MBMotion.quick)) { phase = 3 }
        }
    }
}

private struct GalleryGiftHost: View {
    @State private var travelled = false
    @State private var ring = false
    @State private var toast = false

    var body: some View {
        GeometryReader { g in
            ZStack {
                Circle().fill(MB.well).frame(width: 40, height: 40)
                    .overlay(Circle().stroke(MB.brassHi, lineWidth: 2).opacity(ring ? 1 : 0))
                    .position(x: 44, y: 60)
                Circle().fill(MB.brassHi).frame(width: 44, height: 44)
                    .position(x: travelled ? 44 : g.size.width / 2, y: travelled ? 60 : g.size.height - 80)
                    .scaleEffect(travelled ? 0.9 : 1)
                    .opacity(ring ? 0 : 1)
                if toast {
                    Text("Gift is on its way to Sam.").mbText(.body).padding(MB.Space.m).mbCard(lift: .flat)
                        .position(x: g.size.width / 2, y: 140)
                }
            }
            .task {
                withAnimation(MBMotion.timed(.easeInOut, MBMotion.long)) { travelled = true }
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(MBMotion.timed(.easeOut, MBMotion.long)) { ring = true }
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(MBMotion.timed(.easeOut, MBMotion.quick)) { toast = true }
            }
        }
    }
}

private struct GalleryBellHost: View {
    private struct Row: Identifiable {
        let id: String
        let before: Double
        let after: Double
        let filled: Bool
    }

    private let rows: [Row] = [
        Row(id: "World Index", before: 1_204, after: 1_231, filled: true),
        Row(id: "Energy", before: 88, after: 86, filled: false),
        Row(id: "Metals", before: 310, after: 318, filled: false),
        Row(id: "Grain", before: 43, after: 42, filled: false),
        Row(id: "Shipping", before: 9_860, after: 9_902, filled: false),
    ]
    @State private var settled = 0
    @State private var ring = false

    var body: some View {
        VStack(spacing: MB.Space.s) {
            MBIconView(.bell, size: MB.Icon.l, color: MB.brassHi).opacity(ring ? 1 : 0)
            ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, row: Row) in
                HStack {
                    Text(row.id).mbText(.body)
                    Spacer()
                    if row.filled && settled > i { MBSeal(text: "Filled") }
                    Text((settled > i ? row.after : row.before).formatted(.number.precision(.fractionLength(0))))
                        .mbText(.body, color: settled > i ? MB.ink : MB.inkSoft)
                        .contentTransition(.numericText())
                }
                .padding(MB.Space.m).mbCard(lift: .flat)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .task {
            withAnimation(MBMotion.timed(.easeOut, MBMotion.quick)) { ring = true }
            for i in rows.indices {
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(MBMotion.timed(.easeOut, MBMotion.short)) { settled = i + 1 }
            }
            withAnimation(MBMotion.timed(.easeIn, MBMotion.short)) { ring = false }
        }
    }
}
#endif
