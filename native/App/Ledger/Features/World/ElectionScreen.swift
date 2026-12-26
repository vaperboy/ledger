import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct ElectionKey: Equatable {
    var revision: Int
    var state: ServerElection?
    var live: Bool
}

struct CivicActionButton: View {
    let title: String
    var blockedReason: String? = nil
    var size: MBButtonSize = .regular
    let identifier: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button(title, action: action)
                .buttonStyle(MBPrimaryButtonStyle(size: size))
                .disabled(blockedReason != nil)
                .accessibilityIdentifier(identifier)
            if let blockedReason { Text(blockedReason).mbText(.caption, color: MB.inkFaint) }
        }
    }
}

struct BallotMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.minY + rect.height * 0.22))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.78, y: rect.minY + rect.height * 0.78))
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.78, y: rect.minY + rect.height * 0.22))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.minY + rect.height * 0.78))
        return p
    }
}

struct VoteBar: View {
    let fraction: Double
    let track: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(MBInk(MB.well))
            Capsule().fill(MB.litBrass).frame(width: max(0, track * CGFloat(min(max(fraction, 0), 1))))
        }
        .frame(width: max(0, track), height: 8)
    }
}

struct BallotRow: View {
    let candidate: BallotCandidate
    let marked: Bool
    let selectable: Bool
    let track: CGFloat
    let total: Int
    let shownVotes: Bool
    let sealed: Bool
    let onPick: () -> Void
    @State private var drawn: CGFloat = 0
    @Environment(\.mbMotion) private var motion

    private var accent: MBAccent { .ballot }

    var body: some View {
        let content = HStack(alignment: .top, spacing: MB.Space.m) {
            ZStack {
                RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous).strokeBorder(MB.ink, lineWidth: 2)
                BallotMark()
                    .trim(from: 0, to: motion.reduceMotion ? 1 : drawn)
                    .stroke(accent.color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    .opacity(motion.reduceMotion ? drawn : 1)
                    .padding(MB.Space.xxs)
            }
            .frame(width: 30, height: 30)
            .opacity(selectable || marked ? 1 : 0.35)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.s) {
                    Text(candidate.name).mbText(.name)
                    if candidate.isMe { MBStatusPill(text: "You", state: .live) }
                    if sealed { MBSeal(text: "Elected", feel: .sealThud, cue: .stamp) }
                }
                if let level = candidate.level { Text("Level \(level)").mbText(.caption, color: MB.inkSoft) }
                if candidate.convictions > 0 {
                    Text(candidate.convictions == 1 ? "1 conviction" : "\(candidate.convictions) convictions").mbText(.caption, color: MB.loss)
                }
                if !candidate.manifesto.isEmpty { Text(candidate.manifesto).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                if candidate.promises.isEmpty {
                    Text("No promises made.").mbText(.caption, color: MB.inkFaint)
                } else {
                    ForEach(Array(candidate.promises.enumerated()), id: \.offset) { (_: Int, p: String) in
                        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                            Circle().fill(MB.brass).frame(width: 5, height: 5)
                            Text(p).mbText(.caption, color: MB.inkSoft)
                        }
                    }
                }
                if let v = candidate.votes {
                    HStack(spacing: MB.Space.s) {
                        VoteBar(fraction: shownVotes ? Double(v) / Double(max(1, total)) : 0, track: track)
                        Text("\(v)").mbText(.smallFigure)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        return Group {
            if selectable {
                Button {
                    MBHaptics.play(.tick)
                    onPick()
                } label: { content }
                .buttonStyle(.plain)
                .accessibilityAddTraits(marked ? .isSelected : [])
            } else {
                content
            }
        }
        .onChange(of: marked) { _, now in
            withAnimation(now ? MBMotion.reveal : MBMotion.fade) { drawn = now ? 1 : 0 }
        }
        .onAppear { drawn = marked ? 1 : 0 }
    }
}

struct BallotSlip: View {
    let name: String

    var body: some View {
        HStack(spacing: MB.Space.m) {
            ZStack {
                RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous).strokeBorder(MB.ink, lineWidth: 2)
                BallotMark().stroke(MBAccent.ballot.color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).padding(MB.Space.xxs)
            }
            .frame(width: 30, height: 30)
            Text(name).mbText(.name)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 96)
        .frame(maxWidth: 240)
        .mbCard(lift: .flat)
    }
}

enum VoteStage: Int, Equatable {
    case idle, shown, folded, travelled
}

struct ElectionScreen: View {
    var back: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    @ObservedObject private var world = ServerWorldStore.shared
    @State private var summary: ElectionSummary?
    @State private var standing = false
    @State private var pick: String?
    @State private var casting = false
    @State private var stage: VoteStage = .idle
    @State private var flash = false
    @State private var withdrawing: PendingAction?
    @State private var cardWidth: CGFloat = 0
    @State private var barsShown = Int.max
    @State private var sealShown = true

    private let accent = MBAccent.ballot

    var body: some View {
        let live = world.isLive(online)
        Group {
            if standing, let s = summary {
                StandForm(summary: s) { withAnimation(MBMotion.enter) { standing = false } }
                    .transition(.offset(x: 12).combined(with: .opacity))
            } else {
                ballot(live)
                    .transition(.offset(x: -12).combined(with: .opacity))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !standing { voteInset } }
        .accessibilityIdentifier("world-election")
        .mbScreen(title: "Election", subtitle: summary?.subtitle ?? (live ? "President of your country" : "President of the world"), accent: accent)
        .overlay { flight }
        .mbConfirm($withdrawing)
        .task(id: live) { if live { await world.refresh(store: store) } }
        .task(id: ElectionKey(revision: store.revision, state: world.state, live: live)) { rebuild(live) }
        .task(id: summary?.electionID) { await reveal() }
    }

    private func rebuild(_ live: Bool) {
        guard let e = store.engine else { return }
        if live {
            guard let s = world.state else { summary = nil; return }
            summary = ElectionSummary.server(s, country: world.country, isMe: { (id: String) -> Bool in world.isMe(id, online) },
                                             cash: e.state.cash, currency: e.homeCurrency, saveID: GameStore.saveID(e.state))
        } else if let r = store.cachedWorldRead {
            summary = ElectionSummary.local(e, r)
        }
    }

    private func ballot(_ live: Bool) -> some View {
        MBScroll {
            if live {
                ServerWorldGate { (_: ServerElection) in page }
            } else {
                page
            }
        }
    }

    @ViewBuilder private var page: some View {
        if let s = summary {
            VStack(spacing: MB.Space.gutter) {
                head(s)
                stateCard(s)
                if s.phase != .none { candidatesCard(s) }
                rules(s)
            }
        } else {
            MBSkeletonCard(kind: .hero)
        }
    }

    private func head(_ s: ElectionSummary) -> some View {
        let names: [String] = ["Nominate", "Vote", "Count", "Result"]
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBStatusPill(text: "Official ballot", state: .mark)
            Text("Election of the president").mbText(.cardTitle)
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<4, id: \.self) { (i: Int) in
                    VStack(spacing: MB.Space.s) {
                        ZStack {
                            Circle().strokeBorder(s.phase.checked(i) || s.phase.current(i) ? accent.color : MB.hairStrong, lineWidth: MB.Stroke.rim)
                            if s.phase.checked(i) {
                                Circle().fill(accent.color)
                                MBIconView(.check, size: 14, color: accent.ink)
                            } else if s.phase.current(i) {
                                Circle().fill(accent.color).frame(width: 12, height: 12)
                            }
                        }
                        .frame(width: 28, height: 28)
                        Text(names[i]).mbText(.micro, color: s.phase.checked(i) || s.phase.current(i) ? MB.ink : MB.inkFaint)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .animation(MBMotion.enter, value: s.phase)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(s.phase == .none ? "No election under way" : "Step \(min(max(s.phase.rawValue, 0), 3) + 1) of 4: \(names[min(max(s.phase.rawValue, 0), 3)])")
            Text(s.timeLine).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func stateCard(_ s: ElectionSummary) -> some View {
        switch s.phase {
        case .none:
            EmptyView()
        case .nomination:
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if s.isCandidate {
                    Text("You are a candidate.").mbText(.cardTitle)
                    Text(s.withdrawLine).mbText(.caption, color: MB.inkSoft)
                    Button("Withdraw") {
                        withdrawing = PendingAction(title: "Withdraw your candidacy?",
                                                    message: s.live ? "Your name leaves the ballot." : "Your name leaves the ballot. The fee is not returned.",
                                                    button: "Withdraw", destructive: true) {
                            Task { @MainActor in _ = await CivicActions.withdraw(live: s.live, electionID: s.electionID, store: store) }
                        }
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                } else {
                    Text("Stand for president").mbText(.cardTitle)
                    if let fee = s.fee {
                        HStack(spacing: MB.Space.s) {
                            Text("The fee is").mbText(.body, color: MB.inkSoft)
                            MBMoney(amount: fee, currency: s.currency)
                        }
                        Text("It goes to the treasury and is never given back, win or lose.").mbText(.caption, color: MB.inkSoft)
                    } else {
                        Text("Standing is free.").mbText(.body, color: MB.inkSoft)
                    }
                    CivicActionButton(title: "Stand as a candidate", blockedReason: s.standBlocked, identifier: "election-stand") {
                        withAnimation(MBMotion.enter) { standing = true }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        case .voting:
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if s.iVoted {
                    Text("Your vote is cast.").mbText(.cardTitle, color: MB.gain)
                    Text("One account, one vote. It cannot be changed.").mbText(.caption, color: MB.inkSoft)
                } else if !s.canVote {
                    Text("You cannot vote in this election.").mbText(.cardTitle, color: MB.loss)
                    Text(s.cannotVoteLine).mbText(.caption, color: MB.inkSoft)
                } else {
                    Text("Mark one box.").mbText(.cardTitle)
                    Text("Tap a candidate, then vote. You vote once.").mbText(.caption, color: MB.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        case .counted, .decided:
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if let name = s.winnerName {
                    MBStatusPill(text: s.confirmed ? "Elected" : "Leads the count", state: .mark)
                    Text(name).mbText(.screenTitle)
                    Text(s.confirmed ? "The term runs \(Government.termWeeks) weeks." : "The votes are counted. The winner takes office now.")
                        .mbText(.body, color: MB.inkSoft)
                    if let t = s.turnout { Text("\(t.whole) votes cast.").mbText(.caption, color: MB.inkSoft) }
                } else {
                    Text("No winner").mbText(.cardTitle)
                    Text("The office stays vacant until the next cycle.").mbText(.body, color: MB.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func candidatesCard(_ s: ElectionSummary) -> some View {
        let selectable: Bool = s.phase == .voting && s.canVote && !casting
        let track: CGFloat = max(0, cardWidth - 122)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Candidates").mbText(.overline, color: MB.inkFaint)
            if s.candidates.isEmpty {
                Text(s.phase == .nomination ? "No one has stood yet." : "No candidates.").mbText(.body, color: MB.inkFaint)
            } else {
                ForEach(Array(s.candidates.enumerated()), id: \.element.id) { (i: Int, c: BallotCandidate) in
                    BallotRow(candidate: c, marked: pick == c.id, selectable: selectable, track: track, total: s.totalVotes,
                              shownVotes: barsShown > i, sealed: sealShown && s.phase == .decided && (c.isMe && s.winnerIsMe || c.name == s.winnerName),
                              onPick: { pick = pick == c.id ? nil : c.id })
                        .accessibilityIdentifier("ballot-row-\(i)")
                    if s.live && !c.isMe {
                        NavigationLink { PlayerProfileView(playerID: c.id, knownName: c.name) } label: {
                            Text("Profile, report or block").mbText(.caption, color: MB.brass).frame(minHeight: MB.Space.touch, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("ballot-profile-\(i)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in cardWidth = w }
    }

    private func rules(_ s: ElectionSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("How it works").mbText(.cardTitle)
            Text(s.rules).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private var voteInset: some View {
        if let s = summary, let id = pick, s.phase == .voting, s.canVote, !s.iVoted, let c = s.candidates.first(where: { $0.id == id }) {
            VStack(spacing: MB.Space.m) {
                if stage != .idle {
                    Circle().fill(MBInk(MB.well))
                        .frame(width: 64, height: 64)
                        .overlay { MBIconView(.ballotBox, size: MB.Icon.l, color: accent.color) }
                        .brightness(flash ? 0.25 : 0)
                        .transition(.opacity)
                }
                if casting {
                    Button("Voting") {}
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .environment(\.mbButtonLoading, true)
                        .disabled(true)
                } else {
                    MBConfirmButton(title: "Vote for \(c.name)", doneTitle: "Voted", tone: .gold, identifier: "election-cast") { vote(c, s) }
                }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.m)
        }
    }

    @ViewBuilder private var flight: some View {
        if stage != .idle, let s = summary, let c = s.candidates.first(where: { $0.id == pick }) {
            BallotSlip(name: c.name)
                .scaleEffect(x: 1, y: stage == .folded ? 0.5 : 1, anchor: .top)
                .scaleEffect(stage == .travelled ? 0.25 : 1)
                .offset(y: stage == .travelled ? 300 : 0)
                .opacity(stage == .travelled ? 0 : 1)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    private func vote(_ c: BallotCandidate, _ s: ElectionSummary) {
        guard !casting else { return }
        casting = true
        let reduce: Bool = motion.reduceMotion
        Task { @MainActor in
            withAnimation(MBMotion.fade) { stage = .shown }
            let call = Task { @MainActor in await CivicActions.cast(c.id, live: s.live, electionID: s.electionID, store: store) }
            try? await Task.sleep(for: .milliseconds(150))
            if !reduce {
                withAnimation(MBMotion.exit) { stage = .folded }
                try? await Task.sleep(for: .milliseconds(320))
                withAnimation(MBMotion.zoom) { stage = .travelled }
                try? await Task.sleep(for: .milliseconds(420))
            }
            let ok: Bool = await call.value
            guard ok else {
                withAnimation(MBMotion.timed(.easeInOut, MBMotion.short)) { stage = .idle }
                casting = false
                return
            }
            MBHaptics.play(.tick)
            withAnimation(MBMotion.flashIn) { flash = true }
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(MBMotion.flashOut) { flash = false }
            try? await Task.sleep(for: .milliseconds(310))
            withAnimation(MBMotion.fade) { stage = .idle }
            pick = nil
            casting = false
            store.tell("", "Your vote is cast. The count shows after voting closes.", tone: "good")
        }
    }

    private func reveal() async {
        guard let s = summary, s.phase == .decided, let id = s.electionID else { return }
        let key: String = "world.resultSeen.\(s.saveID).\(id)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        barsShown = 0
        sealShown = false
        for i in 0..<s.candidates.count {
            try? await Task.sleep(for: .milliseconds(220))
            withAnimation(MBMotion.gauge) { barsShown = i + 1 }
        }
        try? await Task.sleep(for: .milliseconds(300))
        sealShown = true
        UserDefaults.standard.set(true, forKey: key)
    }
}

struct PromiseDraft: Equatable {
    var kind: CampaignPromise.Kind
    var on = false
    var value: Double
    var tradeID = ""

    var promise: CampaignPromise { CampaignPromise(kind: kind, value: value, tradeID: kind == .priceSupport ? tradeID : nil) }

    var title: String {
        switch kind { case .transferTax: return "Transfer tax"; case .gainsTax: return "Gains tax"; case .priceSupport: return "Price support" }
    }

    var range: ClosedRange<Double> {
        switch kind { case .transferTax: return GovPolicy.transferRange; case .gainsTax: return GovPolicy.gainsRange; case .priceSupport: return GovPriceSupport.percentRange }
    }

    static func start(_ kind: CampaignPromise.Kind, transfer: Double, gains: Double) -> PromiseDraft {
        func away(_ cur: Double, _ range: ClosedRange<Double>) -> Double {
            let up: Double = cur + GovPolicy.step
            return ((up <= range.upperBound + 1e-9 ? up : cur - GovPolicy.step) * 10_000).rounded() / 10_000
        }
        switch kind {
        case .transferTax: return PromiseDraft(kind: kind, value: away(transfer, GovPolicy.transferRange))
        case .gainsTax: return PromiseDraft(kind: kind, value: away(gains, GovPolicy.gainsRange))
        case .priceSupport: return PromiseDraft(kind: kind, value: 0.05)
        }
    }
}

struct StandForm: View {
    let summary: ElectionSummary
    let done: () -> Void
    @Environment(GameStore.self) private var store
    @State private var manifesto = ""
    @State private var drafts: [PromiseDraft]
    @State private var confirming = false
    @State private var filing = false
    @State private var filed = false
    @State private var choosingTrade = false
    @State private var startCash: Double

    private let accent = MBAccent.ballot

    init(summary: ElectionSummary, done: @escaping () -> Void) {
        self.summary = summary
        self.done = done
        _drafts = State(initialValue: summary.promiseKinds.map { (k: CampaignPromise.Kind) -> PromiseDraft in
            PromiseDraft.start(k, transfer: summary.transferPolicy, gains: summary.gainsPolicy)
        })
        _startCash = State(initialValue: summary.cash)
    }

    private var chosen: [PromiseDraft] { drafts.filter { $0.on } }

    private func current(_ d: PromiseDraft) -> Double { d.kind == .transferTax ? summary.transferPolicy : summary.gainsPolicy }

    private func problem(_ d: PromiseDraft) -> String? {
        if summary.live { return abs(d.value - current(d)) < 1e-6 ? "That is the rate already." : nil }
        guard let r = store.cachedWorldRead else { return nil }
        return Politics.realismProblem(d.promise, policy: r.gov.policy, treasury: r.gov.treasury.balance)
    }

    private var blocked: String? {
        if let b = summary.standBlocked { return b }
        if chosen.count > summary.maxPromises { return "You can make up to \(summary.maxPromises) promises." }
        for d in chosen { if let p = problem(d) { return d.title + ": " + p } }
        if let fee = summary.fee, summary.cash < fee { return "You need \(summary.currency.amount(fee)) in cash." }
        return nil
    }

    var body: some View {
        MBScroll {
            if confirming { confirmPage.transition(.offset(x: 12).combined(with: .opacity)) } else { form.transition(.offset(x: -12).combined(with: .opacity)) }
        }
        .mbSheet(isPresented: $choosingTrade, title: "Choose a trade", detent: .page) {
            VStack(spacing: 0) {
                ForEach(summary.trades) { (t: TradeOption) in
                    Button {
                        if let i = drafts.firstIndex(where: { $0.kind == .priceSupport }) { drafts[i].tradeID = t.id }
                        choosingTrade = false
                    } label: { MBRow(title: t.name) }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        }
        .accessibilityIdentifier("world-stand")
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Manifesto").mbText(.overline, color: MB.inkFaint)
                MBField(text: $manifesto, placeholder: "Say in a few words what you stand for")
                    .onChange(of: manifesto) { _, v in if v.count > summary.manifestoLimit { manifesto = String(v.prefix(summary.manifestoLimit)) } }
                Text("\(manifesto.count) of \(summary.manifestoLimit)").mbText(.micro, color: MB.inkFaint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            Text("Promises, up to \(summary.maxPromises)").mbText(.cardTitle)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(drafts.indices, id: \.self) { (i: Int) in promiseCard(i) }
            CivicActionButton(title: "Continue", blockedReason: blocked, size: .large, identifier: "stand-continue") {
                withAnimation(MBMotion.enter) { confirming = true }
            }
        }
    }

    private func promiseCard(_ i: Int) -> some View {
        let d: PromiseDraft = drafts[i]
        let err: String? = d.on ? problem(d) : nil
        let rateBinding = Binding<Double>(get: { drafts[i].value }, set: { drafts[i].value = $0 })
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text(d.title).mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: $drafts[i].on, label: d.title)
            }
            if d.on {
                HStack {
                    Text(d.kind == .priceSupport ? "Share of sales" : "Rate promised").mbText(.body, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    MBStepper(value: rateBinding.percentPoints, range: d.range.percentPoints, step: (d.kind == .priceSupport ? 0.01 : GovPolicy.step) * 100,
                              unit: "%", decimals: 1, label: d.title)
                }
                .transition(.opacity.combined(with: .offset(y: 8)))
                if d.kind == .priceSupport {
                    Button { choosingTrade = true } label: {
                        MBRow(title: summary.trades.first { $0.id == d.tradeID }?.name ?? "Choose a trade", chevron: true)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .transition(.opacity.combined(with: .offset(y: 8)))
                }
                Group {
                    if let err {
                        HStack(alignment: .top, spacing: MB.Space.s) {
                            MBIconView(.warning, size: 16, color: MB.loss)
                            Text(err).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text(hint(d)).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(MBMotion.enter, value: d.on)
        .mbCard()
    }

    private func hint(_ d: PromiseDraft) -> String {
        switch d.kind {
        case .transferTax, .gainsTax:
            return summary.live ? "Now \(CivicWords.pct1(current(d))). The server checks that the change is within what one term allows."
                : "Now \(CivicWords.pct1(current(d))). A term allows two steps of one point."
        case .priceSupport: return "The state adds this share of a company's weekly sales, within a budget."
        }
    }

    private var confirmPage: some View {
        let fee: Double = summary.fee ?? 0
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBStatusPill(text: "Nomination paper", state: .mark)
                Text(summary.candidates.first { $0.isMe }?.name ?? "You").mbText(.screenTitle)
                if !manifesto.isEmpty { Text(manifesto).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                ForEach(chosen.indices, id: \.self) { (i: Int) in
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Circle().fill(MB.brass).frame(width: 5, height: 5)
                        Text("\(chosen[i].title) \(CivicWords.pct1(chosen[i].value))").mbText(.caption, color: MB.inkSoft)
                    }
                }
                if summary.fee != nil {
                    MBMoney(amount: fee, currency: summary.currency, role: .bigFigure)
                    Text("Your cash").mbText(.caption, color: MB.inkFaint)
                    MBRollingFigure(value: filed ? startCash - fee : startCash, currency: summary.currency, role: .cardFigure, start: .value(startCash))
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    ForEach(consequences, id: \.self) { (t: String) in
                        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                            Circle().fill(MB.brass).frame(width: 5, height: 5)
                            Text(t).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if filed { MBSeal(text: "Filed").transition(.scale(scale: 1.4).combined(with: .opacity)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(MBMotion.zoom, value: filed)
            .mbCard()
            if filing {
                Button("Filing") {}
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, true)
                    .disabled(true)
            } else if !filed {
                MBConfirmButton(title: "Stand", doneTitle: "Filed", tone: .gold, identifier: "stand-confirm") { submit() }.direct()
                Button("Back to the form") { withAnimation(MBMotion.enter) { confirming = false } }
                    .buttonStyle(MBQuietButtonStyle())
            }
        }
    }

    private var consequences: [String] {
        var lines: [String] = []
        if let fee = summary.fee {
            lines.append("You pay \(summary.currency.amount(fee)) now.")
            lines.append("The fee is never returned: not if you lose, not if you withdraw.")
        } else {
            lines.append("Standing is free.")
        }
        lines.append(summary.live ? "Your name and promises go on the public ballot of your country." : "Your name and promises go on the public ballot.")
        let n: Int = chosen.count
        lines.append(n == 0 ? "You make no promises." : "You are held to \(n) promise\(n == 1 ? "" : "s"). The number you keep is published\(summary.live ? "" : " when your term ends").")
        return lines
    }

    private func submit() {
        guard !filing else { return }
        if NameFilter.isBlocked(manifesto) {
            store.show("Those words are not allowed. Change them and try again.", tone: "warn")
            withAnimation(MBMotion.enter) { confirming = false }
            return
        }
        filing = true
        let promises: [PromiseDraft] = chosen
        Task { @MainActor in
            let ok: Bool = await CivicActions.stand(live: summary.live, electionID: summary.electionID, manifesto: manifesto, promises: promises, store: store)
            filing = false
            guard ok else {
                withAnimation(MBMotion.enter) { confirming = false }
                return
            }
            filed = true
            try? await Task.sleep(for: .milliseconds(1200))
            let text: String = summary.fee.map { "You paid \(summary.currency.amount($0)). Your name is on the ballot." } ?? "Your name is on the ballot."
            store.tell("", text, tone: "good")
            done()
        }
    }
}
