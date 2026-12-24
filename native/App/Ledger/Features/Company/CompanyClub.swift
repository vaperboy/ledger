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

    static func make(engine: GameEngine, company: Company) -> ClubSummary? {
        guard let club = engine.clubSummary(companyID: company.id) else { return nil }
        return ClubSummary(club: club, window: engine.transferWindow(companyID: company.id),
                           next: engine.clubNextFixture(companyID: company.id), last: engine.clubLastMatch(companyID: company.id))
    }
}

struct CompanyClub: View {
    enum Part: String, CaseIterable, Hashable { case budget = "Budget", people = "Staff", transfers = "Transfers", sponsors = "Sponsors", table = "Table" }
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var part: Part?
    @State private var candidates: [FootballModel.Coach] = []
    @State private var hiringKind = "coach"
    @State private var pending: PendingAction?
    @State private var wageDraft: Double?

    var body: some View {
        let summary: ClubSummary? = store.memo("club-\(company.id)") { (e: GameEngine) -> ClubSummary? in ClubSummary.make(engine: e, company: company) } ?? nil
        let cur = engine.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let summary {
                match(summary)
                standing(summary.club)
                clubFigures(summary.club, cur)
                tickets(summary.club)
                links(summary, cur)
            } else {
                Text("This club has no league data yet.").mbText(.caption, color: MB.inkFaint)
            }
        }
        .mbConfirm($pending)
        .navigationDestination(item: $part) { (p: Part) in
            Group {
                if let summary { clubPage(p, summary, cur) }
            }
            .mbScreen(title: p.rawValue, subtitle: company.name)
        }
    }

    private func match(_ s: ClubSummary) -> some View {
        let c: FootballModel.Summary = s.club
        let tier: String = c.division == 1 ? "Top flight" : "Second tier"
        let title: String
        let line: String
        if let next = s.next {
            title = next.home ? "\(company.name) against \(next.opponent)" : "\(next.opponent) against \(company.name)"
            let when: String = next.weeksAway == 0 ? "This week" : next.weeksAway == 1 ? "Next week" : "In \(next.weeksAway) weeks"
            line = "\(when) \(next.home ? "at home" : "away") \u{00B7} they are \(ordinal(next.opponentPosition))"
        } else {
            title = "No match scheduled"
            line = "The season is over"
        }
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("\(c.leagueName) \u{00B7} season \(c.season) \u{00B7} \(tier)").mbText(.overline, color: MB.inkSoft)
            Text(title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(line).mbText(.caption, color: MB.inkSoft)
            if let last = s.last {
                let word: String = last.result == "W" ? "Won" : last.result == "L" ? "Lost" : "Drew"
                Text("\(word) \(last.home ? "at home" : "away") against \(last.opponent)").mbText(.caption, color: MB.inkSoft)
            }
            if !c.form.isEmpty {
                HStack(spacing: MB.Space.m) {
                    ForEach(Array(c.form.suffix(5).enumerated()), id: \.offset) { n, r in ClubFormPip(result: r, index: n) }
                }
                .padding(.top, MB.Space.s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("club-match")
    }

    private func standing(_ c: FootballModel.Summary) -> some View {
        let mine: Int = c.table.firstIndex { $0.isYours } ?? 0
        let start: Int = max(0, min(mine - 2, c.table.count - 4))
        let near: [FootballModel.TableRow] = Array(c.table.dropFirst(start).prefix(4))
        return VStack(spacing: 0) {
            ForEach(near) { (r: FootballModel.TableRow) in
                HStack(spacing: MB.Space.m) {
                    Text("\(r.position)").mbText(.rowFigure, color: MB.inkSoft).frame(width: 28, alignment: .leading)
                    Text(r.name).mbText(.body, color: r.isYours ? MB.brass : MB.ink).lineLimit(1)
                    Spacer(minLength: MB.Space.s)
                    Text("\(r.points)").mbText(.rowFigure, color: MB.ink)
                }
                .frame(minHeight: MB.Space.row * 0.75)
                .accessibilityElement(children: .combine)
                MBHairline()
            }
        }
    }

    private func clubFigures(_ c: FootballModel.Summary, _ cur: Currency) -> some View {
        let fill: Double = min(1, max(0, c.fill))
        let gate: String = cur.compact(c.weekly["match"] ?? 0)
        return MBFigureList(rows: [
            MBFigureItem(label: "Stadium", value: c.fill > 0 ? "\(Figures.percent(fill, decimals: 0)) full" : "No match yet", note: c.fill > 0 ? "Last home gate \(gate)" : ""),
            MBFigureItem(label: "Goes to wages", value: Figures.percent(c.wageShare, decimals: 0)),
            MBFigureItem(label: "Squad", value: FootballModel.wordForStrength(c.squadStrength))
        ], identifier: "club-figures")
    }

    private func tickets(_ c: FootballModel.Summary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Ticket price").mbText(.overline, color: MB.inkSoft)
            MBSegmented(selection: ticketBinding(c), items: [-1, 0, 1], title: { ["Low", "Normal", "High"][$0 + 1] }, style: .tabs, label: "Ticket prices")
        }
    }

    private func links(_ s: ClubSummary, _ cur: Currency) -> some View {
        let c = s.club
        let sponsorIncome: Double = c.sponsors.reduce(0) { $0 + $1.weekly }
        let waiting: Bool = c.offers.contains { (entry: (key: String, value: [ClubOffer])) -> Bool in
            !entry.value.isEmpty && !c.sponsors.contains { $0.slot == entry.key }
        }
        let windowText: String = s.window.name.map { $0 == "summer" ? "Summer window open" : "Winter window open" } ?? "Opens in \(s.window.weeksToOpen) wk"
        let pos: String = c.position > 0 ? "\(c.position) of \(c.clubs)" : "\u{2013}"
        let items: [(Part, String)] = [
            (.sponsors, waiting ? "A sponsor wants to talk" : sponsorIncome > 0 ? cur.compact(sponsorIncome) + " a week" : "No income"),
            (.budget, "Wages \(Figures.percent(c.wageShare, decimals: 0))"),
            (.people, "Manager and assistant"),
            (.transfers, windowText),
            (.table, pos),
        ]
        return VStack(spacing: 0) {
            ForEach(items, id: \.0) { item in
                Button { MBHaptics.play(.tick); part = item.0 } label: {
                    MBRow(title: item.0.rawValue, subtitle: item.1, chevron: true, leading: { EmptyView() }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("club-" + item.0.rawValue.lowercased())
                MBHairline()
            }
        }
    }

    private func ordinal(_ n: Int) -> String {
        let tens = n % 100
        if tens >= 11 && tens <= 13 { return "\(n)th" }
        switch n % 10 {
        case 1: return "\(n)st"
        case 2: return "\(n)nd"
        case 3: return "\(n)rd"
        default: return "\(n)th"
        }
    }

    @ViewBuilder private func clubPage(_ p: Part, _ s: ClubSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            switch p {
            case .budget: budget(s.club, cur)
            case .people: people(s.club, cur)
            case .transfers: transfers(s, cur)
            case .sponsors: sponsors(s.club, cur)
            case .table: table(s.club)
            }
            if p == .budget { pastSeasons(s.club, cur) }
        }
        .padding(.horizontal, MB.Space.page)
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

    private func wageBinding(_ c: FootballModel.Summary) -> Binding<Double> {
        Binding<Double>(get: { wageDraft ?? c.wageShare }, set: { (v: Double) in
            wageDraft = v
            store.act { $0.setClubWageShare(companyID: company.id, share: v) }
        })
    }

    private func ticketBinding(_ c: FootballModel.Summary) -> Binding<Int> {
        Binding<Int>(get: { c.ticketLevel }, set: { (v: Int) in
            store.act { $0.setClubTicketLevel(companyID: company.id, level: v) }
        })
    }

    private func budget(_ c: FootballModel.Summary, _ cur: Currency) -> some View {
        let wage: Double = wageDraft ?? c.wageShare
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack {
                    Text("Player wages, share of revenue").mbText(.name, color: MB.ink)
                    Spacer()
                    Text("\(Figures.percent(wage, decimals: 0))").mbText(.rowFigure, color: MB.ink)
                }
                MBSlider(value: wageBinding(c), range: 0.4...0.9, step: 0.01, marks: [MBSliderMark(value: 0.62, label: "Typical")], label: "Player wages")
                Text("Ticket prices").mbText(.name, color: MB.ink)
                MBSegmented(selection: ticketBinding(c), items: [-1, 0, 1], title: { ["Low", "Normal", "High"][$0 + 1] }, style: .tabs, label: "Ticket prices")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            VStack(alignment: .leading, spacing: 0) {
                budgetRow("Television", c.weekly["tv"] ?? 0, cur)
                budgetRow("Sponsors", c.weekly["spons"] ?? 0, cur)
                budgetRow("Merchandise", c.weekly["merch"] ?? 0, cur)
                budgetRow("Gate income, last home match", c.weekly["match"] ?? 0, cur)
                budgetRow("Player wages", c.weekly["wages"] ?? 0, cur)
                budgetRow("Manager and assistant", c.weekly["coaches"] ?? 0, cur)
                budgetRow("Stadium, travel, academy", c.weekly["ops"] ?? 0, cur)
                MBRow(title: "Wages share of revenue") {
                    Text("\(Figures.percent(c.wageToRevenue, decimals: 0))").mbText(.rowFigure, color: c.wageToRevenue > 0.75 ? MB.loss : MB.ink)
                }
                MBRow(title: "Yearly revenue (about)") { Text(cur.compact(c.yearlyRevenue)).mbText(.rowFigure, color: MB.ink) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func budgetRow(_ title: String, _ value: Double, _ cur: Currency) -> some View {
        MBRow(title: title) { Text(cur.compact(value)).mbText(.rowFigure, color: MB.ink) }
    }

    private func people(_ c: FootballModel.Summary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            person(c.coach, kind: "coach", title: "Manager", cur)
            person(c.assistant, kind: "asst", title: "Assistant manager", cur)
            if !candidates.isEmpty {
                Text("Candidates").mbText(.overline, color: MB.inkFaint)
                ForEach(Array(candidates.enumerated()), id: \.element.id) { n, cd in
                    candidateCard(cd, cur).mbStagger(n)
                }
                Button("Cancel") { candidates = [] }.buttonStyle(MBQuietButtonStyle(role: .cancel, textOnly: true))
            }
        }
    }

    private func candidateCard(_ cd: FootballModel.Coach, _ cur: Currency) -> some View {
        HStack(spacing: MB.Space.m) {
            MBPortrait(face: nil, name: cd.name, mood: nil, size: .m, label: cd.name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(cd.name).mbText(.name, color: MB.ink)
                Text("Age \(cd.age) · \(cd.quality) · asks \(cur.compact(cd.wage)) a week").mbText(.caption, color: MB.inkFaint)
            }
            Spacer()
            Button("Hire") { hire(cd) }.buttonStyle(MBSecondaryButtonStyle(size: .small))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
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

    private func person(_ p: FootballModel.Coach?, kind: String, title: String, _ cur: Currency) -> some View {
        let detail: String = p.map { "\($0.name)\($0.interim ? " (interim)" : "") · \($0.quality) · \(cur.compact($0.wage)) a week" } ?? "Vacant"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBPortrait(face: nil, name: p?.name ?? title, mood: nil, size: .m, label: p?.name ?? title, ring: .none)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name, color: MB.ink)
                    Text(detail).mbText(.caption, color: MB.inkFaint)
                }
                Spacer()
            }
            HStack(spacing: MB.Space.m) {
                Button(p == nil ? "Find one" : "Replace") {
                    hiringKind = kind
                    candidates = store.act { $0.clubCandidates(companyID: company.id, kind: kind) } ?? []
                    if candidates.isEmpty { store.show("Nobody suitable is available right now.", tone: "warn") }
                }.buttonStyle(MBSecondaryButtonStyle(size: .small))
                if let p { Button("Dismiss") { askDismiss(p, kind: kind) }.buttonStyle(MBQuietButtonStyle(role: .cancel)) }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func askDismiss(_ p: FootballModel.Coach, kind: String) {
        let message: String = kind == "coach" ? "The assistant steps in until you hire a new manager. Results can suffer in between." : "The club has no assistant until you hire one."
        pending = PendingAction(title: "Dismiss \(p.name)?", message: message, button: "Dismiss", destructive: true, alwaysAsk: true, tone: .danger, icon: "person.badge.minus") {
            if store.act({ $0.dismissCoach(companyID: company.id, kind: kind) }) == true { MBHaptics.play(.refuse); store.show("\(p.name) has gone.", tone: "n") }
            else { store.show("\(p.name) is no longer in post.", tone: "warn") }
        }
    }

    private func transfers(_ s: ClubSummary, _ cur: Currency) -> some View {
        let open: Bool = s.window.name != nil
        let weeks: Int = max(0, s.window.weeksToOpen)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Bought").mbText(.caption, color: MB.inkFaint)
                    Text(cur.compact(s.club.tradedIn)).mbText(.cardFigure, color: MB.ink)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text("Sold").mbText(.caption, color: MB.inkFaint)
                    Text(cur.compact(s.club.tradedOut)).mbText(.cardFigure, color: MB.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            if !open {
                MBLockedCard(title: "Transfer window closed", requirement: "Opens in \(Figures.counted(weeks, "week", "weeks"))", progress: min(1, max(0, 1 - Double(weeks) / 26))) {
                    Color.clear.frame(height: 40)
                }
            }
            ForEach(0..<FootballModel.tiers.count, id: \.self) { (i: Int) in tierCard(i, windowOpen: open, cur) }
        }
    }

    private func tierCard(_ i: Int, windowOpen: Bool, _ cur: Currency) -> some View {
        let t = FootballModel.tiers[i]
        let fee: Double = engine.signingFee(companyID: company.id, tier: i)
        let strength: String = t.strength < 2 ? "a small" : t.strength < 5 ? "a solid" : "a big"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(t.name).mbText(.name, color: MB.ink)
            Text("\(cur.compact(fee)) fee, written off over three years · \(strength) boost to the squad").mbText(.caption, color: MB.inkFaint)
            MBConfirmButton(title: "Sign", doneTitle: "Signed", tone: .gold) { sign(i, fee, cur) }
                .disabled(!windowOpen)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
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
