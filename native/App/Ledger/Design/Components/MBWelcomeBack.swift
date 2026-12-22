import SwiftUI
import Countries

struct MBWelcomeBack: View {
    enum Phase: Equatable {
        case loading(done: Int)
        case ready
        case offline
        case quiet
    }

    let summary: WelcomeBackSummary
    let currency: Currency
    let phase: Phase
    let onContinue: () -> Void
    let onOpen: (NavRoute) -> Void

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focused: Bool

    private static let tasks: [String] = [
        "Checking your auctions and sales",
        "Reading offers and messages",
        "Preparing your report"
    ]

    private var finished: Int {
        switch phase {
        case .loading(let done): return done
        default: return Self.tasks.count
        }
    }

    private var arrived: Bool {
        if case .loading = phase { return false }
        return true
    }

    private var progress: Double { Double(finished) / Double(Self.tasks.count) }

    var body: some View {
        ZStack {
            MBGround()
            LinearGradient(colors: [MB.brassHi.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 320)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: MB.Space.l) {
                Spacer(minLength: MB.Space.xl)
                crown
                Text("Welcome back, \(summary.rank)")
                    .mbText(.overline, color: MB.brass)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focused)
                figure
                if arrived, phase != .quiet, let pill = summary.waiting.first { waitingPill(pill) }
                checklist
                if arrived { details }
                Spacer(minLength: MB.Space.l)
                footer
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.l)
        }
        .contentShape(Rectangle())
        .onTapGesture { if arrived { onContinue() } }
        .onAppear { focused = true }
        .animation(reduceMotion ? MBMotion.resolved(.fade) : MBMotion.resolved(.enter), value: phase)
    }

    private var crown: some View {
        MBIconView(.crown, size: 22, color: MB.brass)
            .frame(width: 44, height: 44)
            .background(Circle().fill(MB.portraitWell))
            .overlay(Circle().stroke(MB.brass.opacity(0.4), lineWidth: 1.5))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var figure: some View {
        switch summary.headline {
        case .money(let amount, _, let caption):
            VStack(spacing: MB.Space.s) {
                Text("While you were away").mbText(.overline, color: MB.inkSoft)
                if arrived {
                    MBRollingFigure(value: amount, currency: currency, role: .displayFigure, kind: .change, tint: MB.gain, start: .zero, duration: MBMotion.long)
                } else {
                    MBMoney(amount: 0, currency: currency, role: .displayFigure, kind: .change).hidden()
                }
                Text(caption).mbText(.caption, color: MB.inkSoft)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("While you were away, \(MBMoneyFormat.parts(amount, currency: currency, signed: true, short: false).spoken). \(caption)")
        case .none:
            if arrived {
                Text("Quiet while you were away.").mbText(.cardTitle, color: MB.ink)
            }
        }
    }

    private func waitingPill(_ text: String) -> some View {
        Text(text)
            .mbText(.body, color: MB.brass)
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.s)
            .mbGlass(Capsule(), tint: MB.buttonTint)
            .overlay(Capsule().stroke(MB.brass, lineWidth: 1))
            .transition(.opacity)
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(Array(Self.tasks.enumerated()), id: \.offset) { (i: Int, name: String) in
                let done: Bool = i < finished
                let failed: Bool = i == 0 && phase == .offline
                HStack(spacing: MB.Space.m) {
                    ZStack {
                        Circle().stroke(failed ? MB.caution : MB.brass, lineWidth: 1.5)
                        if done {
                            MBIconView(failed ? .warning : .check, size: 12, color: failed ? MB.caution : MB.brass)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: 24, height: 24)
                    Text(failed ? "Offline: showing what is saved" : name)
                        .mbText(.name, color: done ? MB.ink : MB.inkSoft)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(done ? "Done" : "Waiting")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, MB.Space.s)
    }

    @ViewBuilder private var details: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if phase == .quiet {
                Text("Nothing needed you while you were away.").mbText(.body, color: MB.inkSoft)
            }
            ForEach(summary.items.prefix(4)) { (item: AwayItem) in
                row(item)
            }
            if summary.items.count > 4 {
                Text("and \(summary.items.count - 4) more").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(summary.notes, id: \.self) { (line: String) in
                Text(line).mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }

    @ViewBuilder private func row(_ item: AwayItem) -> some View {
        let content = MBRow(title: item.text, chevron: item.link != nil, leading: {
            MBIconView(Self.icon(item.kind), size: 18, color: MB.brass)
                .frame(width: 40, height: 40)
                .mbWell(radius: 20)
        }, trailing: {
            if let amount = item.amount {
                MBMoney(amount: amount, currency: currency, role: .rowFigure, kind: .change)
            }
        })
        if let link = item.link {
            Button { onOpen(link) } label: { content }.buttonStyle(MBRowButtonStyle())
        } else {
            content
        }
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: MB.Space.m) {
            if arrived {
                Button("Continue", action: onContinue)
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("welcome-continue")
            } else {
                VStack(spacing: MB.Space.s) {
                    GeometryReader { (geo: GeometryProxy) in
                        ZStack(alignment: .leading) {
                            Capsule().fill(MB.hair)
                            Capsule().fill(MB.brass).frame(width: geo.size.width * progress)
                        }
                    }
                    .frame(height: 2)
                    HStack {
                        Text("Processing").mbText(.overline, color: MB.inkSoft)
                        Spacer()
                        Text("\(Figures.percent(progress, decimals: 0))").mbText(.overline, color: MB.inkSoft)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Processing")
                .accessibilityValue("Processing, \(Figures.percent(progress, decimals: 0))")
            }
            Text(summary.motto).mbText(.caption, color: MB.inkFaint)
        }
    }

    private static func icon(_ kind: AwayItem.Kind) -> MBIcon {
        switch kind {
        case .auction: return .gavel
        case .sale: return .coin
        case .offer: return .handshake
        case .decision: return .document
        case .gift: return .gift
        case .message: return .inbox
        case .market: return .chartUp
        case .rival: return .flag
        case .news: return .newspaper
        }
    }
}
