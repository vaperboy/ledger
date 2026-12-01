import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

extension GameStore {
    /// Online the country's tax rates are the server's; the local government mirrors them so every screen and tax in the game agrees.
    func adoptServerRates(_ c: ServerCountry) {
        guard let e = engine, let g = GovernmentBridge.world(e.state).government,
              g.policy.transferTax != c.transferTax || g.policy.gainsTax != c.gainsTax else { return }
        act { (eng: inout GameEngine) -> Void in
            eng.update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
                GovernmentBridge.adoptRates(&s, transferTax: c.transferTax, gainsTax: c.gainsTax)
            }
        }
    }
}

enum ServerWorldWords {
    static func when(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .shortened) }

    static func left(_ d: Date) -> String {
        let secs: TimeInterval = d.timeIntervalSinceNow
        if secs <= 0 { return "a moment" }
        let days: Int = Int(secs / 86_400)
        let hours: Int = Int(secs / 3_600)
        if days >= 1 { return days == 1 ? "1 day" : "\(days) days" }
        if hours >= 1 { return hours == 1 ? "1 hour" : "\(hours) hours" }
        return "under an hour"
    }

    static func promise(_ p: ServerElection.Promise) -> String {
        switch p.kind {
        case "transferTax": return "Transfer tax to \(CivicWords.pct1(p.value))"
        case "gainsTax": return "Gains tax to \(CivicWords.pct1(p.value))"
        default: return p.kind
        }
    }

    static func initials(_ name: String) -> String {
        let parts: [Substring] = name.split(separator: " ")
        let s: String = parts.prefix(2).compactMap { (p: Substring) -> String? in p.first.map { String($0) } }.joined()
        return s.isEmpty ? "?" : s.uppercased()
    }
}

/// Shows the server's world once it has loaded, and a loading or error page until then; never sample data.
struct ServerWorldGate<Content: View>: View {
    @ObservedObject private var world = ServerWorldStore.shared
    @Environment(GameStore.self) var store
    var palette: OutsidePalette
    var content: (ServerElection) -> Content

    init(palette: OutsidePalette, @ViewBuilder content: @escaping (ServerElection) -> Content) {
        self.palette = palette
        self.content = content
    }

    var body: some View {
        if let s = world.state {
            VStack(alignment: .leading, spacing: 12) {
                if let note = world.staleNote { Text(note).textStyle(.caption, tint: palette.loss) }
                content(s)
            }
        } else if case .failed(let why) = world.phase {
            EmptyState(glyph: Glyph.civicDome, title: "The shared world did not open", message: why, actionTitle: "Try again",
                       action: { Task { @MainActor in await world.refresh(store: store, force: true) } })
                .frame(maxWidth: .infinity, minHeight: 240)
        } else {
            VStack(spacing: 10) {
                ProgressView().tint(palette.inkSoft)
                Text("Opening the shared world").textStyle(.caption, tint: palette.inkFaint)
            }
            .frame(maxWidth: .infinity, minHeight: 240)
        }
    }
}

struct OnlineElectionScreen: View {
    var back: () -> Void
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var world = ServerWorldStore.shared
    @State private var standing = false
    @State private var pick: String? = nil
    private let P: OutsidePalette = .ballot

    var body: some View {
        Group {
            if standing, let el = world.state?.election, let c = world.country {
                OnlineStandForm(election: el, country: c) { standing = false }
            } else {
                CivicPage(spacing: 18) {
                    CivicHeader(title: "Election", subtitle: "President of your country", onBack: back)
                    ServerWorldGate(palette: P) { (s: ServerElection) in page(s) }
                }
            }
        }
        .outsideScreen(.ballot)
        .task { await world.refresh(store: store, force: true) }
        .accessibilityIdentifier("world-election")
    }

    private func phase(_ el: ServerElection.Election?) -> Int {
        guard let el else { return -1 }
        switch el.status {
        case "nomination": return 0
        case "voting": return 1
        case "closed": return el.winnerID == nil ? -1 : 3
        default: return -1
        }
    }

    @ViewBuilder private func page(_ s: ServerElection) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            sheetHead(s)
            if let el = s.election {
                stateBlock(el)
                if el.candidates.isEmpty {
                    Text(el.status == "nomination" ? "No one has stood yet." : "No candidates.").textStyle(.body, tint: P.inkFaint)
                } else {
                    ballotPaper(el)
                }
                if let pk = pick, el.status == "voting", el.canVote, !el.iVoted, let c = el.candidates.first(where: { (x: ServerElection.Candidate) -> Bool in x.id == pk }) {
                    voteBar(el, c)
                }
            }
            rules
        }
    }

    private func sheetHead(_ s: ServerElection) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Rectangle().fill(P.ink).frame(height: 4)
            Text("OFFICIAL BALLOT").font(.system(size: 11, weight: .bold)).tracking(2.4).foregroundStyle(P.inkFaint)
            Text("Election of the president").font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(P.ink)
            steps(phase(s.election))
            Text(timeLine(s)).textStyle(.body).fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(P.ink).frame(height: 1)
        }
    }

    private func steps(_ phase: Int) -> some View {
        let names: [String] = ["Nominate", "Vote", "Count", "Result"]
        return HStack(alignment: .top, spacing: 0) {
            ForEach(0..<4, id: \.self) { (i: Int) in
                VStack(spacing: 6) {
                    ZStack {
                        Circle().strokeBorder(i <= phase ? P.accent : P.lineStrong.opacity(0.4), lineWidth: 2)
                        if i < phase || phase == 3 {
                            Circle().fill(P.accent)
                            GlyphView(glyph: Glyph.check, size: 14, weight: 2.4, tint: P.onAccent)
                        } else if i == phase { Circle().fill(P.accent).frame(width: 12, height: 12) }
                    }
                    .frame(width: 28, height: 28)
                    Text(names[i]).font(.system(size: 11, weight: i == phase ? .bold : .medium)).foregroundStyle(i <= phase ? P.ink : P.inkFaint)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phase >= 0 ? "Step \(min(phase, 3) + 1) of 4: \(names[min(phase, 3)])" : "No election under way")
    }

    private func timeLine(_ s: ServerElection) -> String {
        guard let el = s.election else { return noElectionLine(s) }
        switch el.status {
        case "nomination": return "Nominations close in \(ServerWorldWords.left(el.nominateUntil)), then voting runs until \(ServerWorldWords.when(el.votingUntil))."
        case "voting": return "Voting closes in \(ServerWorldWords.left(el.votingUntil)). The count is shown only after that."
        default: return el.winnerID == nil ? noElectionLine(s) : "The result is final. The winner took office when the vote closed."
        }
    }

    private func noElectionLine(_ s: ServerElection) -> String {
        if let p = s.president { return "\(world.isMe(p.id, online) ? "You hold" : p.name + " holds") the office until \(ServerWorldWords.when(p.termEnd)). A new vote opens when the term ends." }
        return "No vote is under way. The server opens a new one soon."
    }

    @ViewBuilder private func stateBlock(_ el: ServerElection.Election) -> some View {
        switch el.status {
        case "nomination": nominationBlock(el)
        case "voting": votingBlock(el)
        default: resultBlock(el)
        }
    }

    private func nominationBlock(_ el: ServerElection.Election) -> some View {
        let mine: Bool = el.candidates.contains { (c: ServerElection.Candidate) -> Bool in world.isMe(c.id, online) }
        return VStack(alignment: .leading, spacing: 10) {
            if mine {
                Text("You are a candidate.").textStyle(.headline)
                Text("Withdraw any time before nominations close.").textStyle(.caption)
                Button("Withdraw") { withdraw(el) }.buttonStyle(SecondaryButtonStyle(tint: P.loss)).disabled(world.busy)
            } else {
                Text("Stand for president").font(.system(size: 18, weight: .semibold, design: .serif)).foregroundStyle(P.ink)
                Text("Standing is free. Your name and promises go on the ballot every player in your country sees.").textStyle(.body)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryAction(title: "Stand as a candidate",
                              blockedReason: el.canStand ? nil : "You cannot stand: you must live here, be far enough into the game, and not be barred.",
                              identifier: "election-stand") { standing = true }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(P.ink, lineWidth: 1.5))
    }

    private func votingBlock(_ el: ServerElection.Election) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if el.iVoted {
                Text("Your vote is cast.").textStyle(.headline, tint: P.gain)
                Text("One account, one vote. It cannot be changed.").textStyle(.caption)
            } else if !el.canVote {
                Text("You cannot vote in this election.").textStyle(.headline, tint: P.loss)
                Text("Voters must live here, be far enough into the game, and not be barred.").textStyle(.caption)
            } else {
                Text("Mark one box.").textStyle(.headline)
                Text("Tap a candidate, then confirm. You vote once.").textStyle(.caption)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(P.ink, lineWidth: 1.5))
    }

    private func resultBlock(_ el: ServerElection.Election) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let name = el.winnerName {
                Text("Elected").font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(P.accent2)
                Text(el.winnerID.map { (id: String) -> Bool in world.isMe(id, online) } == true ? "You" : name)
                    .font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(P.ink)
                if let t = el.turnout { Text("\(t) vote\(t == 1 ? "" : "s") cast.").textStyle(.body) }
            } else {
                Text("No winner").font(.system(size: 24, weight: .semibold, design: .serif)).foregroundStyle(P.ink)
                Text("The office stays vacant until the next vote.").textStyle(.body)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(P.accent2, lineWidth: 2))
    }

    private func ballotPaper(_ el: ServerElection.Election) -> some View {
        let total: Int = max(1, el.candidates.reduce(0) { (a: Int, c: ServerElection.Candidate) -> Int in a + (c.votes ?? 0) })
        let selectable: Bool = el.status == "voting" && el.canVote && !el.iVoted
        return VStack(alignment: .leading, spacing: 0) {
            Text("CANDIDATES").font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(P.inkFaint).padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(Array(el.candidates.enumerated()), id: \.element.id) { (i: Int, c: ServerElection.Candidate) in
                    if i > 0 { Rectangle().fill(P.ink).frame(height: 1) }
                    candidateRow(c, total: total, selectable: selectable)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(P.ink, lineWidth: 1.5))
        }
    }

    private func candidateRow(_ c: ServerElection.Candidate, total: Int, selectable: Bool) -> some View {
        let marked: Bool = pick == c.id
        let me: Bool = world.isMe(c.id, online)
        let row = HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 3).strokeBorder(P.ink, lineWidth: 2)
                if marked { GlyphView(glyph: Glyph.check, size: 22, weight: 2.6, tint: P.accent) }
            }
            .frame(width: 30, height: 30).opacity(selectable || marked ? 1 : 0.35)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(me ? "You" : c.name).font(.system(size: 19, weight: .semibold, design: .serif)).foregroundStyle(P.ink)
                    if me { CivicTag(text: "You", tint: P.accent) }
                }
                if let level = c.level { Text("Level \(level)").textStyle(.caption, tint: P.inkFaint) }
                if c.convictions > 0 {
                    Text("\(c.convictions) conviction\(c.convictions == 1 ? "" : "s") on record").textStyle(.caption, tint: P.loss)
                }
                if !c.manifesto.isEmpty { Text(c.manifesto).textStyle(.body).fixedSize(horizontal: false, vertical: true) }
                if c.promises.isEmpty {
                    Text("No promises made.").textStyle(.caption, tint: P.inkFaint)
                } else {
                    ForEach(Array(c.promises.enumerated()), id: \.offset) { (_: Int, p: ServerElection.Promise) in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\u{2022}").foregroundStyle(P.accent)
                            Text(ServerWorldWords.promise(p)).textStyle(.caption, tint: P.inkSoft)
                        }
                    }
                }
                if let v = c.votes {
                    HStack(spacing: 8) {
                        GeometryReader { (g: GeometryProxy) in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(P.cardDeep)
                                Rectangle().fill(P.accent).frame(width: g.size.width * CGFloat(v) / CGFloat(total))
                            }
                        }
                        .frame(height: 8)
                        Text("\(v)").font(.system(size: 13, weight: .bold).monospacedDigit()).foregroundStyle(P.ink)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14).contentShape(Rectangle())
        return Group {
            if selectable {
                Button {
                    MBHaptics.play(.select)
                    pick = marked ? nil : c.id
                } label: { row }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(marked ? .isSelected : [])
            } else {
                row
            }
        }
    }

    private func voteBar(_ el: ServerElection.Election, _ c: ServerElection.Candidate) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Vote for \(world.isMe(c.id, online) ? "yourself" : c.name)?").textStyle(.headline)
            Text("You can vote once and it cannot be changed. How the votes stand stays hidden until voting closes.").textStyle(.caption)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Not yet") { pick = nil }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
                Button("Cast my vote") { cast(el, c) }.buttonStyle(PrimaryButtonStyle(fullWidth: true)).disabled(world.busy)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(P.cardDeep))
        .mbPending(OverlayLedger.shared.isPending("ballot:\(el.id)"))
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("HOW IT WORKS").font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(P.inkFaint)
            Text("Every player in your country shares one election. A candidate may make up to 3 promises about the tax rates, each checked against what the office can really do. The server counts the vote at its deadline and the winner takes office at once.")
                .textStyle(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func cast(_ el: ServerElection.Election, _ c: ServerElection.Candidate) {
        let spec = WriteSpec(op: "cast_ballot", args: ["p_election": el.id, "p_candidate": c.id], label: "Vote for \(c.name)", scope: "ballot:\(el.id)",
                             needsLiveLink: false, once: true, expiresAt: el.votingUntil)
        Task { @MainActor in
            var voice: String?
            let why: String? = await world.run(store: store) { (server: SupabaseOnlineService) -> Void in
                let result: WriteResult = await OnlineActions.shared.perform(spec) { (key: String) -> Bool in
                    try await server.castBallot(electionID: el.id, candidateID: c.id, key: key)
                }
                if case .rolledBack(let words) = result { voice = words }
            }
            if let refused = voice ?? why { pick = nil; MBHaptics.play(.refuse); store.tell("", refused, tone: "warn"); return }
            pick = nil
            store.outcome(chosen: "Voted for \(c.name)", result: "Your vote is cast. The count shows after voting closes.")
        }
    }

    private func withdraw(_ el: ServerElection.Election) {
        Task { @MainActor in
            let why: String? = await world.run(store: store) { (server: SupabaseOnlineService) -> Void in
                try await server.withdrawCandidacy(el.id)
            }
            if let why { MBHaptics.play(.refuse); store.tell("", why, tone: "warn") }
        }
    }
}

private struct OnlineDraft: Equatable {
    var kind: String
    var on = false
    var value: Double

    var title: String { kind == "transferTax" ? "Transfer tax" : "Gains tax" }
    var range: ClosedRange<Double> { kind == "transferTax" ? GovPolicy.transferRange : GovPolicy.gainsRange }

    static func start(_ kind: String, current: Double) -> OnlineDraft {
        let range: ClosedRange<Double> = kind == "transferTax" ? GovPolicy.transferRange : GovPolicy.gainsRange
        let up: Double = current + GovPolicy.step
        let v: Double = up <= range.upperBound + 1e-9 ? up : current - GovPolicy.step
        return OnlineDraft(kind: kind, value: (v * 10_000).rounded() / 10_000)
    }
}

struct OnlineStandForm: View {
    var election: ServerElection.Election
    var country: ServerCountry
    var done: () -> Void
    @Environment(GameStore.self) var store
    @ObservedObject private var world = ServerWorldStore.shared
    @State private var manifesto = ""
    @State private var drafts: [OnlineDraft]
    @State private var confirming = false
    private let P: OutsidePalette = .ballot
    private let limit = 300

    init(election: ServerElection.Election, country: ServerCountry, done: @escaping () -> Void) {
        self.election = election
        self.country = country
        self.done = done
        _drafts = State(initialValue: [OnlineDraft.start("transferTax", current: country.transferTax), OnlineDraft.start("gainsTax", current: country.gainsTax)])
    }

    private func current(_ d: OnlineDraft) -> Double { d.kind == "transferTax" ? country.transferTax : country.gainsTax }

    private func problem(_ d: OnlineDraft) -> String? {
        abs(d.value - current(d)) < 1e-6 ? "That is the rate already." : nil
    }

    private var chosen: [OnlineDraft] { drafts.filter { $0.on } }

    private var blocked: String? {
        if !election.canStand { return "You cannot stand: you must live here, be far enough into the game, and not be barred." }
        for d in chosen { if let p = problem(d) { return d.title + ": " + p } }
        return nil
    }

    var body: some View {
        CivicPage(spacing: 18) {
            CivicHeader(title: confirming ? "Confirm" : "Stand for president", subtitle: "Nomination form",
                        onBack: { if confirming { confirming = false } else { done() } })
            if confirming { confirmPage } else { form }
        }
        .accessibilityIdentifier("world-stand")
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("MANIFESTO").font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(P.inkFaint)
                TextField("Say in a few words what you stand for", text: $manifesto, axis: .vertical)
                    .lineLimit(3...6)
                    .font(.system(size: 16)).foregroundStyle(P.ink)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 4).fill(P.card))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(P.ink, lineWidth: 1.5))
                    .onChange(of: manifesto) { _, v in if v.count > limit { manifesto = String(v.prefix(limit)) } }
                Text("\(manifesto.count) of \(limit)").textStyle(.caption, tint: P.inkFaint)
            }
            Text("PROMISES, UP TO 3").font(.system(size: 11, weight: .bold)).tracking(2).foregroundStyle(P.inkFaint)
            ForEach(drafts.indices, id: \.self) { (i: Int) in promiseCard(i) }
            PrimaryAction(title: "Continue", blockedReason: blocked, identifier: "stand-continue") { confirming = true }
        }
    }

    private func promiseCard(_ i: Int) -> some View {
        let d: OnlineDraft = drafts[i]
        let err: String? = d.on ? problem(d) : nil
        return VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $drafts[i].on) {
                Text(d.title).font(.system(size: 17, weight: .semibold, design: .serif)).foregroundStyle(P.ink)
            }
            .tint(P.accent)
            if d.on {
                HStack {
                    Text("Rate promised").textStyle(.body)
                    Spacer(minLength: 8)
                    CivicStepper(value: $drafts[i].value, range: d.range, step: GovPolicy.step, format: CivicWords.pct1, tint: P.accent, ink: P.ink, fill: P.cardDeep)
                }
                if let err {
                    HStack(alignment: .top, spacing: 8) {
                        GlyphView(glyph: Glyph.warning, size: 16, weight: 1.8, tint: P.loss)
                        Text(err).textStyle(.caption, tint: P.loss).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Now \(CivicWords.pct1(current(d))). The server checks that the change is within what one term allows.")
                        .textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 4).fill(P.card))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(d.on ? P.ink : P.line, lineWidth: d.on ? 1.5 : 1))
    }

    private var confirmPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("If you stand").font(.system(size: 24, weight: .semibold, design: .serif)).foregroundStyle(P.ink)
            VStack(alignment: .leading, spacing: 10) {
                line("Standing is free.")
                line("Your name and promises go on the public ballot of your country.")
                line(chosen.isEmpty ? "You make no promises." : "You are held to \(chosen.count) promise\(chosen.count == 1 ? "" : "s"). The number you keep is published.")
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(P.ink, lineWidth: 1.5))
            CivicHoldButton(title: "stand", tint: P.accent, ink: P.ink, identifier: "stand-confirm") { submit() }
            Button("Back to the form") { confirming = false }.buttonStyle(TertiaryButtonStyle(fullWidth: true))
        }
    }

    private func line(_ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\u{2022}").foregroundStyle(P.accent)
            Text(t).textStyle(.body).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func submit() {
        let words: String = manifesto.trimmingCharacters(in: .whitespacesAndNewlines)
        let promises: [(kind: String, value: Double)] = chosen.map { (d: OnlineDraft) -> (kind: String, value: Double) in (kind: d.kind, value: d.value) }
        let id: String = election.id
        Task { @MainActor in
            let why: String? = await world.run(store: store) { (server: SupabaseOnlineService) -> Void in
                try await server.standForElection(id, manifesto: words, promises: promises)
            }
            if let why {
                MBHaptics.play(.refuse)
                store.tell("", why, tone: "warn")
                confirming = false
                return
            }
            store.outcome(chosen: "Stood for president", result: "Your name is on the ballot.")
            done()
        }
    }
}

struct OnlinePresidentScreen: View {
    var back: () -> Void
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var world = ServerWorldStore.shared
    @State private var transferEdit: Double? = nil
    @State private var gainsEdit: Double? = nil
    private let P: OutsidePalette = .oval

    var body: some View {
        CivicPage(spacing: 18) {
            CivicHeader(title: "President's desk", subtitle: world.country?.isPresident == true ? "You hold the office" : "Rates of your country", onBack: back)
            ServerWorldGate(palette: P) { (s: ServerElection) in
                VStack(alignment: .leading, spacing: 18) {
                    seat(s)
                    if let c = world.country {
                        if c.isPresident == true { ratesDesk(c) }
                        ratesCard(c)
                    }
                }
            }
        }
        .outsideScreen(.oval)
        .task { await world.refresh(store: store, force: true) }
        .accessibilityIdentifier("world-president")
    }

    private func seat(_ s: ServerElection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                GlyphView(glyph: Glyph.podium, size: 20, weight: 1.6, tint: P.accent)
                Text("The office").textStyle(.label)
            }
            if let o = s.president {
                Text(world.isMe(o.id, online) ? "You" : o.name).font(.system(size: 30, weight: .medium, design: .serif)).foregroundStyle(P.ink)
                Text("Term ends \(ServerWorldWords.when(o.termEnd)), in \(ServerWorldWords.left(o.termEnd))").textStyle(.caption)
                if !o.promises.isEmpty {
                    Rectangle().fill(P.accent.opacity(0.4)).frame(height: 1)
                    Text("Promises").textStyle(.label)
                    ForEach(Array(o.promises.enumerated()), id: \.offset) { (_: Int, p: ServerElection.Promise) in
                        HStack(spacing: 10) {
                            ZStack {
                                Circle().strokeBorder(p.kept ? P.gain : P.lineStrong, lineWidth: 1.5)
                                if p.kept { GlyphView(glyph: Glyph.check, size: 12, weight: 2.4, tint: P.gain) }
                            }
                            .frame(width: 22, height: 22)
                            Text(ServerWorldWords.promise(p)).textStyle(.body)
                            Spacer(minLength: 6)
                            Text(p.kept ? "Kept" : "Not yet").textStyle(.caption, tint: p.kept ? P.gain : P.inkFaint)
                        }
                    }
                }
            } else {
                Text("The office is vacant").font(.system(size: 26, weight: .medium, design: .serif)).foregroundStyle(P.ink)
                Text("When a president is in office, only they can change the rates. See Election for the vote.")
                    .textStyle(.body).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(LinearGradient(colors: [P.card, P.cardDeep], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(P.accent.opacity(0.5), lineWidth: 1))
    }

    private func ratesCard(_ c: ServerCountry) -> some View {
        desk("Rates in force") {
            HStack {
                Text("Transfer tax").textStyle(.headline)
                Spacer(minLength: 8)
                Text(CivicWords.pct1(c.transferTax)).font(.system(size: 17, weight: .semibold, design: .serif).monospacedDigit()).foregroundStyle(P.ink)
            }
            Rectangle().fill(P.hairline).frame(height: 1)
            HStack {
                Text("Gains tax").textStyle(.headline)
                Spacer(minLength: 8)
                Text(CivicWords.pct1(c.gainsTax)).font(.system(size: 17, weight: .semibold, design: .serif).monospacedDigit()).foregroundStyle(P.ink)
            }
            Text("These are the same for every player in the country, and the game uses them.")
                .textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ratesDesk(_ c: ServerCountry) -> some View {
        let t: Double = transferEdit ?? c.transferTax
        let g: Double = gainsEdit ?? c.gainsTax
        let tLow: Double = max(GovPolicy.transferRange.lowerBound, c.transferTax - GovPolicy.step)
        let tHigh: Double = min(GovPolicy.transferRange.upperBound, c.transferTax + GovPolicy.step)
        let gLow: Double = max(GovPolicy.gainsRange.lowerBound, c.gainsTax - GovPolicy.step)
        let gHigh: Double = min(GovPolicy.gainsRange.upperBound, c.gainsTax + GovPolicy.step)
        let changed: Bool = abs(t - c.transferTax) > 1e-9 || abs(g - c.gainsTax) > 1e-9
        return desk("New rates") {
            rateRow("Transfer tax", now: c.transferTax, value: Binding<Double>(get: { t }, set: { transferEdit = $0 }), range: tLow...tHigh)
            Rectangle().fill(P.hairline).frame(height: 1)
            rateRow("Gains tax", now: c.gainsTax, value: Binding<Double>(get: { g }, set: { gainsEdit = $0 }), range: gLow...gHigh)
            PrimaryAction(title: "Set the new rates", blockedReason: changed ? nil : "Move a rate by one point to change it.", identifier: "president-propose-rates") {
                setRates(c, transfer: t, gains: g)
            }
            Text("One point at a time, and not too often: the server refuses a change that comes too soon. The new rates start at once for everyone.")
                .textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rateRow(_ title: String, now: Double, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).textStyle(.headline)
                Text("Now \(CivicWords.pct1(now))").textStyle(.caption)
            }
            Spacer(minLength: 8)
            CivicStepper(value: value, range: range, step: GovPolicy.step, format: CivicWords.pct1, tint: P.accent, ink: P.ink, fill: P.cardDeep)
        }
    }

    private func setRates(_ c: ServerCountry, transfer: Double, gains: Double) {
        let code: String = c.country
        Task { @MainActor in
            let why: String? = await world.run(store: store) { (server: SupabaseOnlineService) -> Void in
                try await server.setCountryPolicy(country: code, transferTax: transfer, gainsTax: gains)
            }
            if let why { MBHaptics.play(.refuse); store.tell("", why, tone: "warn"); return }
            transferEdit = nil
            gainsEdit = nil
            store.outcome(chosen: "Set new rates", result: "Transfer tax \(CivicWords.pct1(transfer)), gains tax \(CivicWords.pct1(gains)). They apply now.")
        }
    }

    private func desk<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).textStyle(.label)
            VStack(alignment: .leading, spacing: 14) { content() }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(P.card))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(P.line, lineWidth: 1))
        }
    }
}
