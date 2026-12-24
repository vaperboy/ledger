import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

typealias ClubOffer = (id: Int, name: String, weekly: Double, years: Int)

struct ClubSummary {
    let club: FootballModel.Summary
    let window: (name: String?, weeksToOpen: Int)
    let next: FootballModel.Fixture?
    let last: FootballModel.Played?
    let gates: [Int: FootballModel.Gate]
    let squad: [FootballModel.Player]
    let coachFaces: [Int: String]

    static func make(engine: GameEngine, company: Company) -> ClubSummary? {
        guard let club = engine.clubSummary(companyID: company.id) else { return nil }
        var gates: [Int: FootballModel.Gate] = [:]
        for level in -1...1 { gates[level] = engine.clubGate(companyID: company.id, level: level) }
        var faces: [Int: String] = [:]
        for coach in [club.coach, club.assistant].compactMap({ $0 }) { faces[coach.id] = engine.clubCoachFace(companyID: company.id, coach: coach) }
        return ClubSummary(club: club, window: engine.transferWindow(companyID: company.id),
                           next: engine.clubNextFixture(companyID: company.id), last: engine.clubLastMatch(companyID: company.id), gates: gates,
                           squad: engine.clubSquad(companyID: company.id), coachFaces: faces)
    }

    @MainActor static func held(_ store: GameStore, company: Company) -> ClubSummary? {
        store.memo("club-\(company.id)") { (e: GameEngine) -> ClubSummary? in make(engine: e, company: company) } ?? nil
    }

    static func ordinal(_ n: Int) -> String {
        let tens: Int = n % 100
        if tens >= 11 && tens <= 13 { return "\(n)th" }
        switch n % 10 {
        case 1: return "\(n)st"
        case 2: return "\(n)nd"
        case 3: return "\(n)rd"
        default: return "\(n)th"
        }
    }

    static func place(_ n: Int) -> String {
        let words: [String] = ["First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth", "Ninth", "Tenth"]
        return n >= 1 && n <= words.count ? words[n - 1] : ordinal(n)
    }

    static func headline(position: Int, played: Int, weeksAway: Int?, opponentPosition: Int) -> String {
        guard let weeksAway else { return position > 0 ? "\(place(position)), and the season is over" : "The season is over" }
        guard position > 0, played > 0 else { return "A new season begins" }
        let place: String = place(position)
        if weeksAway > 1 { return "\(place), \(weeksAway) weeks to the next match" }
        let when: String = weeksAway == 0 ? "this week" : "next week"
        if abs(opponentPosition - position) <= 2 { return "\(place), and \(when) matters" }
        return "\(place), with a match \(when)"
    }
}

struct CompanyClub: View {
    enum Tab: String, CaseIterable, Hashable { case squad = "Squad", tickets = "Tickets", staff = "Staff" }
    enum Page: Hashable { case club, sponsors, table }
    @Environment(GameStore.self) var store
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type
    var engine: GameEngine
    var company: Company
    @State private var page: Page?
    @State private var tab: Tab = .squad

    var body: some View {
        let summary: ClubSummary? = ClubSummary.held(store, company: company)
        let cur: Currency = engine.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let summary {
                hero(summary)
                standing(summary.club)
                match(summary, cur)
                doors
                links(summary, cur)
            } else {
                Text("This club has no league data yet.").mbText(.caption, color: MB.inkFaint)
            }
        }
        .navigationDestination(item: $page) { (p: Page) in
            ClubPages(company: company, page: p, tab: $tab)
                .modifier(CompanyColours(companyID: company.id))
        }
    }

    private func open(_ p: Page, _ t: Tab? = nil) {
        if let t { tab = t }
        page = p
    }

    private func hero(_ s: ClubSummary) -> some View {
        let c: FootballModel.Summary = s.club
        let tier: String = c.division == 1 ? "Top flight" : "Second tier"
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBArt(.file("club.stadium"), contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(height: 200)
                .accessibilityHidden(true)
            Text("\(c.leagueName) \u{00B7} season \(c.season) \u{00B7} \(tier)").mbText(.overline, color: MB.inkSoft)
            Text(ClubSummary.headline(position: c.position, played: c.played, weeksAway: s.next?.weeksAway, opponentPosition: s.next?.opponentPosition ?? 0))
                .mbText(.pageTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func standing(_ c: FootballModel.Summary) -> some View {
        let mine: Int = c.table.firstIndex { $0.isYours } ?? 0
        let start: Int = max(0, min(mine - 2, c.table.count - 4))
        let near: [FootballModel.TableRow] = Array(c.table.dropFirst(start).prefix(4))
        return Button { MBHaptics.play(.tick); open(.table) } label: {
            VStack(spacing: 0) {
                ForEach(near) { (r: FootballModel.TableRow) in
                    let ink: Color = r.isYours && palette.isPhone ? palette.look.onAccent : MB.ink
                    HStack(spacing: MB.Space.m) {
                        Text("\(r.position)").mbText(.rowFigure, color: ink).frame(width: 28, alignment: .leading)
                        Text(r.name).mbText(r.isYours ? .bodyStrong : .body, color: ink).lineLimit(1)
                        Spacer(minLength: MB.Space.s)
                        Text("\(r.points)").mbText(.rowFigure, color: ink)
                    }
                    .padding(.horizontal, MB.Space.m)
                    .frame(minHeight: MB.Space.touch)
                    .background {
                        if r.isYours {
                            RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(palette.isPhone ? palette.look.accent : MB.selectedTop)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityHint("Shows the full table")
        .accessibilityIdentifier("club-table")
    }

    private func match(_ s: ClubSummary, _ cur: Currency) -> some View {
        let c: FootballModel.Summary = s.club
        let title: String
        if let next = s.next {
            let when: String = next.weeksAway == 0 ? "This week" : next.weeksAway == 1 ? "Next week" : "In \(next.weeksAway) weeks"
            title = "\(when) against \(next.opponent), \(next.home ? "at home" : "away")"
        } else {
            title = "No match scheduled"
        }
        let level: Int = min(1, max(-1, c.ticketLevel))
        let sold: String = c.fill > 0 ? Figures.percent(min(1, c.fill), decimals: 0) : "\u{2013}"
        let price: String = s.gates[level].map { cur.amount(cur.tidy($0.price)) } ?? "\u{2013}"
        let chance: String = s.next.map { Figures.percent($0.winChance, decimals: 0) } ?? "\u{2013}"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            figureLine([(sold, "sold last home match"), (price, "a ticket"), (chance, "to win")])
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("club-figures")
            if let next = s.next {
                Text("\(next.opponent) are \(ClubSummary.ordinal(next.opponentPosition))").mbText(.caption, color: MB.inkSoft)
            }
            if let last = s.last {
                let word: String = last.result == "W" ? "Won" : last.result == "L" ? "Lost" : "Drew"
                Text("\(word) \(last.home ? "at home" : "away") against \(last.opponent)").mbText(.caption, color: MB.inkSoft)
            }
            if !c.form.isEmpty {
                HStack(spacing: MB.Space.m) {
                    ForEach(Array(c.form.suffix(5).enumerated()), id: \.offset) { n, r in ClubFormPip(result: r, index: n) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("club-match")
    }

    private func figureLine(_ items: [(value: String, label: String)]) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        return layout {
            ForEach(items, id: \.label) { (item: (value: String, label: String)) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(item.value).mbText(.cardFigure, color: MB.ink)
                    Text(item.label).mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var doors: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.m)) : AnyLayout(HStackLayout(spacing: MB.Space.m))
        return layout {
            Button("Squad") { open(.club, .squad) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("club-transfers")
            Button("Tickets") { open(.club, .tickets) }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("club-budget")
        }
    }

    private func links(_ s: ClubSummary, _ cur: Currency) -> some View {
        let c: FootballModel.Summary = s.club
        let sponsorIncome: Double = c.sponsors.reduce(0) { $0 + $1.weekly }
        let waiting: Bool = c.offers.contains { (entry: (key: String, value: [ClubOffer])) -> Bool in
            !entry.value.isEmpty && !c.sponsors.contains { $0.slot == entry.key }
        }
        let sponsorLine: String = waiting ? "A sponsor wants to talk" : sponsorIncome > 0 ? cur.compact(sponsorIncome) + " a week" : "No income"
        return VStack(spacing: 0) {
            linkRow("Manager and assistant", c.coach?.name ?? "No manager", "club-staff") { open(.club, .staff) }
            linkRow("Sponsors", sponsorLine, "club-sponsors") { open(.sponsors) }
        }
    }

    private func linkRow(_ title: String, _ line: String, _ identifier: String, _ run: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button { MBHaptics.play(.tick); run() } label: {
                MBRow(title: title, subtitle: line, chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier(identifier)
            MBHairline()
        }
    }
}

private struct ClubPages: View {
    @Environment(GameStore.self) var store
    var company: Company
    var page: CompanyClub.Page
    @Binding var tab: CompanyClub.Tab
    @State private var candidates: [FootballModel.Coach] = []
    @State private var hiringKind = "coach"
    @State private var pending: PendingAction?
    @State private var wageDraft: Double?
    @State private var ticketDraft: Int?

    private var title: String {
        switch page {
        case .club: return tab.rawValue
        case .sponsors: return "Sponsors"
        case .table: return "Table"
        }
    }

    var body: some View {
        MBScroll {
            if let e = store.engine, let summary = ClubSummary.held(store, company: company) {
                content(summary, e, e.currency(for: company))
            }
        }
        .mbConfirm($pending)
        .mbScreen(title: title, subtitle: company.name)
    }

    @ViewBuilder private func content(_ s: ClubSummary, _ e: GameEngine, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            switch page {
            case .club:
                MBSegmented(selection: $tab, items: CompanyClub.Tab.allCases, title: { (t: CompanyClub.Tab) -> String in t.rawValue }, style: .tabs, label: "Club",
                            identifier: { (t: CompanyClub.Tab) -> String in "club-tab-" + t.rawValue.lowercased() })
                switch tab {
                case .squad: squad(s, e, cur)
                case .tickets: tickets(s, cur)
                case .staff: people(s, e, cur)
                }
            case .sponsors: sponsors(s.club, cur)
            case .table: table(s.club)
            }
        }
    }

    private func squad(_ s: ClubSummary, _ e: GameEngine, _ cur: Currency) -> some View {
        let c: FootballModel.Summary = s.club
        let open: Bool = s.window.name != nil
        let weeks: Int = max(0, s.window.weeksToOpen)
        let windowText: String = s.window.name.map { $0 == "summer" ? "Summer window open" : "Winter window open" } ?? "Transfer window closed"
        let share: Double = wageDraft ?? c.wageShare
        let safe: Double = FootballModel.safeWageShare
        let over: Bool = c.wageToRevenue > safe
        let wageBill: Double = s.squad.reduce(0) { $0 + $1.wage }
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            LazyVStack(spacing: 0) {
                ForEach(s.squad) { (p: FootballModel.Player) in playerRow(p, cur) }
            }
            VStack(spacing: 0) {
                figureRow("Squad", nil, FootballModel.wordForStrength(c.squadStrength))
                figureRow("Player wages", "a week", cur.compact(wageBill))
                figureRow("Bought", nil, cur.compact(c.tradedIn))
                figureRow("Sold", nil, cur.compact(c.tradedOut))
            }
            Text(windowText).mbText(.overline, color: MB.inkSoft)
            if !open {
                MBLockedCard(title: "Transfer window closed", requirement: "Opens in \(Figures.counted(weeks, "week", "weeks"))", progress: min(1, max(0, 1 - Double(weeks) / 26))) {
                    Color.clear.frame(height: 40)
                }
            }
            VStack(spacing: 0) {
                ForEach(0..<FootballModel.tiers.count, id: \.self) { (i: Int) in tierRow(i, e, windowOpen: open, cur) }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Pay from what you earn").mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(Figures.percent(c.wageToRevenue, decimals: 0)).mbText(.rowFigure, color: over ? MB.loss : MB.ink)
                }
                Text("Safe up to \(Figures.percent(safe, decimals: 0))").mbText(.caption, color: MB.inkSoft)
                MBProgressBar(fraction: c.wageToRevenue, tint: over ? MB.loss : MB.caution, height: 8)
            }
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Player wage budget").mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(Figures.percent(share, decimals: 0)).mbText(.rowFigure, color: MB.ink)
                }
                Text("\(cur.compact(FootballModel.weeklyWages(share: share, revenue: c.yearlyRevenue))) a week").mbText(.caption, color: MB.inkSoft)
                MBSlider(value: Binding<Double>(get: { share }, set: { (v: Double) in wageDraft = v }),
                         range: 0.4...0.9, step: 0.01, marks: [MBSliderMark(value: 0.62, label: "Typical")], label: "Player wages")
            }
            Button("Save") { saveWages() }
                .buttonStyle(MBPrimaryButtonStyle())
                .disabled(wageDraft == nil || wageDraft == c.wageShare)
                .accessibilityIdentifier("club-save-wages")
        }
    }

    private func playerRow(_ p: FootballModel.Player, _ cur: Currency) -> some View {
        let contract: String = p.weeksLeft <= 26 ? "contract ends" : "\(p.weeksLeft) weeks left"
        return VStack(spacing: 0) {
            personLine(name: "\(p.name), \(p.number)", face: p.face, detail: "\(p.position.rawValue), \(p.age) \u{00B7} skill \(p.skill) \u{00B7} \(contract)", wage: cur.compact(p.wage))
                .padding(.vertical, MB.Space.s)
            MBHairline()
        }
    }

    private func saveWages() {
        guard let share = wageDraft, store.act({ $0.setClubWageShare(companyID: company.id, share: share) }) != nil else { return }
        wageDraft = nil
        store.show("Saved.", tone: "good")
    }

    private func saveTickets() {
        guard let level = ticketDraft, store.act({ $0.setClubTicketLevel(companyID: company.id, level: level) }) != nil else { return }
        ticketDraft = nil
        store.show("Saved.", tone: "good")
    }

    private func tickets(_ s: ClubSummary, _ cur: Currency) -> some View {
        let c: FootballModel.Summary = s.club
        let level: Int = min(1, max(-1, ticketDraft ?? c.ticketLevel))
        let effect: String = s.gates[level].map { "About \(Figures.percent($0.fill, decimals: 0)) full and \(cur.compact($0.money)) a home match" } ?? ""
        let price: String = s.gates[level].map { cur.amount(cur.tidy($0.price)) } ?? "\u{2013}"
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Ticket price").mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text("\(price), \(["low", "normal", "high"][level + 1])").mbText(.rowFigure, color: MB.ink)
                }
                MBSlider(value: Binding<Double>(get: { Double(level) }, set: { (v: Double) in ticketDraft = Int(v.rounded()) }),
                         range: -1...1, step: 1, label: "Ticket prices")
                HStack {
                    Text("Full stadium").mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text("More money").mbText(.caption, color: MB.inkSoft)
                }
                if !effect.isEmpty { Text(effect).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true) }
            }
            Button("Save") { saveTickets() }
                .buttonStyle(MBPrimaryButtonStyle())
                .disabled(ticketDraft == nil || ticketDraft == c.ticketLevel)
                .accessibilityIdentifier("club-save-tickets")
            money(s, cur)
            pastSeasons(c, cur)
        }
    }

    private func money(_ s: ClubSummary, _ cur: Currency) -> some View {
        let c: FootballModel.Summary = s.club
        let signed: Double = FootballModel.weeklyWages(share: s.squad.reduce(0) { $0 + $1.extraShare }, revenue: c.yearlyRevenue)
        return VStack(alignment: .leading, spacing: 0) {
            figureRow("Television", "a week", cur.compact(c.weekly["tv"] ?? 0))
            figureRow("Sponsors", "a week", cur.compact(c.weekly["spons"] ?? 0))
            figureRow("Merchandise", "a week", cur.compact(c.weekly["merch"] ?? 0))
            figureRow("Gate income, last home match", nil, cur.compact(c.weekly["match"] ?? 0))
            figureRow("Player wages", "a week", cur.compact(c.weekly["wages"] ?? 0))
            if signed > 0 { figureRow("Signed players", "a week", cur.compact(signed)) }
            figureRow("Manager and assistant", "a week", cur.compact(c.weekly["coaches"] ?? 0))
            figureRow("Stadium, travel, academy", "a week", cur.compact(c.weekly["ops"] ?? 0))
            figureRow("Yearly revenue (about)", nil, cur.compact(c.yearlyRevenue))
        }
    }

    private func figureRow(_ title: String, _ note: String?, _ value: String) -> some View {
        VStack(spacing: 0) {
            MBRow(title: title, subtitle: note) { Text(value).mbText(.rowFigure, color: MB.ink) }
            MBHairline()
        }
    }

    private func pastSeasons(_ c: FootballModel.Summary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if c.debt > 0 {
                MBRow(title: "Club debt", subtitle: "Taken over when you bought the club") {
                    Text(cur.compact(c.debt)).mbText(.rowFigure, color: MB.loss)
                }
            }
            if !c.seasons.isEmpty {
                Text("Past seasons").mbText(.overline, color: MB.inkFaint).padding(.vertical, MB.Space.s)
                ForEach(Array(c.seasons.enumerated()), id: \.offset) { _, s in
                    MBRow(title: "Season \(s.season)") {
                        Text("Position \(s.rank)\(s.division == 2 ? " (second tier)" : "")").mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
        }
    }

    private func people(_ s: ClubSummary, _ e: GameEngine, _ cur: Currency) -> some View {
        let c: FootballModel.Summary = s.club
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            person(c.coach, face: c.coach.flatMap { s.coachFaces[$0.id] }, kind: "coach", title: "Manager", cur)
            person(c.assistant, face: c.assistant.flatMap { s.coachFaces[$0.id] }, kind: "asst", title: "Assistant manager", cur)
            if !candidates.isEmpty {
                Text("Candidates").mbText(.overline, color: MB.inkFaint)
                VStack(spacing: 0) {
                    ForEach(Array(candidates.enumerated()), id: \.element.id) { n, cd in
                        candidateRow(cd, face: e.clubCoachFace(companyID: company.id, coach: cd), cur).mbStagger(n)
                    }
                }
                Button("Cancel") { candidates = [] }.buttonStyle(MBQuietButtonStyle(role: .cancel, textOnly: true))
            }
        }
    }

    private func personLine(name: String, face: String?, detail: String, wage: String) -> some View {
        HStack(spacing: MB.Space.m) {
            MBPortrait(face: face.map { MBArtKey.face($0) }, name: name, mood: nil, size: .m, label: name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(name).mbText(.name, color: MB.ink)
                Text(detail).mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            if !wage.isEmpty {
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(wage).mbText(.rowFigure, color: MB.ink)
                    Text("a week").mbText(.caption, color: MB.inkSoft)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func candidateRow(_ cd: FootballModel.Coach, face: String?, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            personLine(name: cd.name, face: face, detail: "Age \(cd.age) \u{00B7} \(cd.quality)", wage: cur.compact(cd.wage))
            Button("Hire") { hire(cd) }.buttonStyle(MBSecondaryButtonStyle(size: .compact))
            MBHairline()
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hire(_ cd: FootballModel.Coach) {
        let kind: String = hiringKind
        let post: String = kind == "coach" ? "manager" : "assistant manager"
        if store.act({ $0.hireCoach(companyID: company.id, coach: cd, kind: kind) }) == true {
            candidates = []
            MBHaptics.play(.personJoin)
            MBSound.play(.personJoin)
            store.show("\(cd.name) is the new \(post).", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("\(cd.name) could not be hired: the club is not able to take on a \(post) now.", tone: "warn")
        }
    }

    private func person(_ p: FootballModel.Coach?, face: String?, kind: String, title: String, _ cur: Currency) -> some View {
        let detail: String = p.map { "\(title)\($0.interim ? " (interim)" : "") \u{00B7} \($0.quality)" } ?? "Vacant"
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            personLine(name: p?.name ?? title, face: face, detail: detail, wage: p.map { cur.compact($0.wage) } ?? "")
            HStack(spacing: MB.Space.m) {
                Button(p == nil ? "Find one" : "Replace") {
                    hiringKind = kind
                    candidates = store.act { $0.clubCandidates(companyID: company.id, kind: kind) } ?? []
                    if candidates.isEmpty { store.show("Nobody suitable is available right now.", tone: "warn") }
                }.buttonStyle(MBSecondaryButtonStyle(size: .compact))
                if let p { Button("Dismiss") { askDismiss(p, kind: kind) }.buttonStyle(MBQuietButtonStyle(role: .cancel)) }
                Spacer()
            }
            MBHairline()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func askDismiss(_ p: FootballModel.Coach, kind: String) {
        let message: String = kind == "coach" ? "The assistant steps in until you hire a new manager. Results can suffer in between." : "The club has no assistant until you hire one."
        pending = PendingAction(title: "Dismiss \(p.name)?", message: message, button: "Dismiss", destructive: true, alwaysAsk: true, tone: .danger, icon: "person.badge.minus") {
            if store.act({ $0.dismissCoach(companyID: company.id, kind: kind) }) == true { MBHaptics.play(.refuse); store.show("\(p.name) has gone.", tone: "n") }
            else { store.show("\(p.name) is no longer in post.", tone: "warn") }
        }
    }

    private func tierRow(_ i: Int, _ engine: GameEngine, windowOpen: Bool, _ cur: Currency) -> some View {
        let t = FootballModel.tiers[i]
        let fee: Double = engine.signingFee(companyID: company.id, tier: i)
        let strength: String = t.strength < 2 ? "a small" : t.strength < 5 ? "a solid" : "a big"
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: t.name, subtitle: "Gives \(strength) boost to the squad") {
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(cur.compact(fee)).mbText(.rowFigure, color: MB.ink)
                    Text("fee over 3 years").mbText(.caption, color: MB.inkSoft)
                }
            }
            MBConfirmButton(title: "Sign", doneTitle: "Signed", tone: .gold) { sign(i, fee, cur) }
                .disabled(!windowOpen)
            MBHairline()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbStagger(i)
    }

    private func sign(_ i: Int, _ fee: Double, _ cur: Currency) {
        switch store.act({ $0.signPlayer(companyID: company.id, tier: i) }) {
        case .ok?: store.show("Signed.", tone: "good")
        case .closed?: store.show("The transfer window is closed.", tone: "warn")
        default: store.show("The club needs \(cur.compact(fee)) in cash.", tone: "warn")
        }
    }

    private func sponsors(_ c: FootballModel.Summary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            ForEach(Array(FootballModel.slots.enumerated()), id: \.offset) { (_: Int, slot: (key: String, title: String, share: Double)) in
                sponsorSlot(c, slot.key, slot.title, cur)
            }
        }
    }

    private func sponsorSlot(_ c: FootballModel.Summary, _ key: String, _ title: String, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text(title).mbText(.cardTitle, color: MB.ink)
                Spacer()
                if c.sponsors.contains(where: { $0.slot == key }) { MBSeal(text: "Signed", feel: nil, cue: nil) }
            }
            if let s = c.sponsors.first(where: { $0.slot == key }) {
                MBRow(title: s.name, subtitle: String(format: "%.1f years left", s.yearsLeft)) {
                    Text(cur.compact(s.weekly) + " / wk").mbText(.rowFigure, color: MB.ink)
                }
            } else if let offers = c.offers[key], !offers.isEmpty {
                ForEach(Array(offers.enumerated()), id: \.offset) { (_: Int, o: ClubOffer) in offerRow(o, key, cur) }
            } else {
                Text("No offers right now.").mbText(.caption, color: MB.inkFaint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func offerRow(_ o: ClubOffer, _ key: String, _ cur: Currency) -> some View {
        let plural: String = o.years == 1 ? "" : "s"
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: o.name, subtitle: "\(cur.compact(o.weekly)) a week · \(o.years) year\(plural)")
            MBConfirmButton(title: "Sign", doneTitle: "Signed", tone: .gold) {
                if store.act({ $0.signSponsor(companyID: company.id, slot: key, offerID: o.id) }) == .ok {
                    MBHaptics.play(.stamp)
                    MBSound.play(.stamp)
                    store.show("\(o.name) signed.", tone: "good")
                } else { store.show("That offer is no longer available.", tone: "warn") }
            }
        }
    }

    private func table(_ c: FootballModel.Summary) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(c.table) { (r: FootballModel.TableRow) in
                MBRow(title: r.name + (r.isYours ? " (you)" : "")) {
                    Text("\(r.position)").mbText(.rowFigure, color: MB.inkSoft).frame(width: 28, alignment: .leading)
                } trailing: {
                    Text("\(r.played)  ·  \(r.points) pts").mbText(.caption, color: MB.ink)
                }
                .padding(.horizontal, MB.Space.s)
                .background {
                    if r.isYours {
                        RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(MB.selectedTop)
                            .overlay(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

private struct ClubFormPip: View {
    let result: String
    let index: Int
    @State private var lit = false
    @Environment(\.mbMotion) private var motion

    private var colour: Color { result == "W" ? MB.gain : result == "L" ? MB.loss : MB.inkFaint }

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            Circle().fill(colour).frame(width: 12, height: 12)
            Text(result).mbText(.micro, color: MB.inkSoft)
        }
        .opacity(lit ? 1 : 0.2)
        .onAppear {
            if motion.reduceMotion { withAnimation(MBMotion.fade) { lit = true } }
            else { withAnimation(MBMotion.enter.delay(MBMotion.stagger * Double(index))) { lit = true } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(result == "W" ? "Win" : result == "L" ? "Loss" : "Draw")
    }
}
