import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct HireOfferPage: View {
    var summary: HireTalkSummary
    var outcome: HireOutcome?
    var closed: Bool
    var pick: (Double) -> Void
    var walk: () -> Void
    var done: () -> Void
    var terms: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    private var cur: Currency { summary.currency.value }
    private var pronoun: PeoplePronoun { PeoplePronoun.of(face: summary.face, name: summary.name) }

    static func words(_ outcome: HireOutcome?, firstName: String, cur: Currency) -> String {
        switch outcome {
        case nil: return "What are you offering?"
        case .hired?: return "Deal. \(firstName) will start straight away."
        case .countered(let amount, let isFinal)?:
            return isFinal ? "\(cur.amount(amount)) a month is as low as I will go." : "I would take it for \(cur.amount(amount)) a month."
        case .refused?: return "That is not a serious offer. Come closer to what the job pays."
        case .walkedAway?: return "\(firstName) has lost patience and taken another job."
        case .taken?: return "\(firstName) has taken another job."
        case .termsRefused(let why)?, .blocked(let why)?: return why
        }
    }

    static func rule(_ p: PeoplePronoun) -> String {
        "Pay what \(p.subject) asks or more, and \(p.subject) says yes. Pay less, and \(p.subject) may bargain or say no."
    }

    private var says: String {
        outcome == nil ? "I ask for \(cur.amount(summary.listedAsk)) a month." : Self.words(outcome, firstName: summary.firstName, cur: cur)
    }

    private var countered: Double? {
        if case .countered(let amount, _)? = outcome { return amount }
        return nil
    }

    var body: some View {
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                PeopleCutout(face: summary.face, name: summary.name, height: 260)
                    .overlay(alignment: .topTrailing) {
                        PeopleSays(text: says, name: summary.firstName)
                            .frame(maxWidth: 190)
                            .padding(.top, MB.Space.xl)
                            .accessibilityIdentifier("hire-talk-reply")
                    }
                if closed { closedPart } else { openPart }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, MB.Space.xl)
        }
        .mbScreen(title: "Your offer", subtitle: "to " + summary.name)
        .coachAnchor(.hireTalk)
    }

    private var closedPart: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleHeadline(title: Self.words(outcome, firstName: summary.firstName, cur: cur))
            PeopleWideButton(title: "Done", id: "hire-talk-done", action: done)
        }
    }

    private var openPart: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            PeopleHeadline(title: "What will you pay \(summary.firstName)?", line: Self.rule(pronoun))
            if let problem = summary.problem {
                Text(problem).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
            }
            if let amount = countered {
                PeopleWideButton(title: "Pay \(cur.amount(amount))", disabled: summary.problem != nil, id: "hire-talk-counter") { pick(amount) }
            }
            cards
            VStack(spacing: 0) {
                Button("Terms and extras", action: terms)
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("hire-talk-change-terms")
                Button("Walk away", action: walk)
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("hire-talk-walk")
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var cards: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout {
            ForEach(Array(HireTalkSummary.simplePicks.enumerated()), id: \.offset) { n, p in
                card(n, p.tier, p.title)
            }
        }
    }

    private func card(_ n: Int, _ tier: Int, _ title: String) -> some View {
        let wage: Double = HireTalkSummary.tierWage(market: summary.market, tier: tier, cur: cur)
        return Button {
            MBHaptics.play(.select)
            pick(wage)
        } label: {
            VStack(spacing: MB.Space.xs) {
                Text(title).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                Text(cur.amount(wage)).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.vertical, MB.Space.m)
            .padding(.horizontal, MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MBInk(MB.well)))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(summary.problem != nil)
        .accessibilityLabel("Offer \(cur.amount(wage)) a month, \(title.lowercased())")
        .accessibilityIdentifier("chat-answer-\(n)")
    }
}

struct HireTermsPage: View {
    var summary: HireTalkSummary
    var draft: HireDraft
    var flatTitle: String?
    var picks: Int
    var drag: (Double) -> Void
    var send: () -> Void
    var flat: () -> Void
    var choose: (String, String) -> Void
    var promise: () -> Void
    var hearAsk: () -> Void
    @State private var open: String?

    private var cur: Currency { summary.currency.value }

    var body: some View {
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                pay
                odds
                PeopleWideButton(title: "Send the offer", disabled: summary.problem != nil, id: "hire-talk-send", action: send)
                if summary.ask == nil {
                    PeopleWideButton(title: "Hear their ask", primary: false, id: "hire-talk-ask", action: hearAsk)
                }
                extras
                known
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, MB.Space.xl)
        }
        .mbScreen(title: "Terms and extras", subtitle: "for " + summary.name)
    }

    private var pay: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let problem = summary.problem {
                Text(problem).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: MB.Space.xxs) {
                Text(cur.amount(summary.shownOffer)).mbText(.pageTitle).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityIdentifier("hire-talk-pay")
                Text("a month").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            MBPayTalk(track: MBTalkRouter.payTrack(summary, theirAsk: summary.listedAsk)) { (v: Double) -> Void in drag(v) }
                .id(picks)
            VStack(spacing: MB.Space.xxs) {
                Text("Average \(cur.amount(summary.market))").mbText(.caption, color: MB.inkSoft)
                Text("Costs you \(cur.amount(summary.monthlyCost)) a month in all, \(summary.hourlyText) an hour")
                    .mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                if summary.recruits {
                    Text(summary.freeReplacement ? "Free replacement, no hiring cost" : "Plus \(cur.amount(Hiring.recruitmentFee(monthlyWage: summary.shownOffer))) once to hire")
                        .mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                }
                if summary.lifted { Text("Lifted to the minimum wage.").mbText(.caption, color: MB.caution) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var odds: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack {
                Text("Chance of a yes").mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(Figures.percent(summary.chance, decimals: 0)).mbText(.rowFigure)
            }
            MBProgressBar(fraction: summary.chance, tint: summary.chance < 0.34 ? MB.caution : MB.gain)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hire-talk-chance")
    }

    private var groups: [HireTermGroup] { summary.simple ? [] : HireTerms.groups(summary, draft) }

    @ViewBuilder private var extras: some View {
        if flatTitle != nil || !groups.isEmpty {
            MBRowStack(inset: 0) {
                if let flatTitle {
                    PeopleLink(icon: nil, title: flatTitle, id: "hire-staff-flat", action: flat)
                }
                ForEach(groups, id: \.id) { (g: HireTermGroup) in
                    PeopleLink(icon: nil, title: g.title, value: g.current, id: "hire-term-" + g.id) {
                        if g.id == "promises" { promise() } else { open = open == g.id ? nil : g.id }
                    }
                    if open == g.id { choices(g) }
                }
            }
        }
    }

    private func choices(_ g: HireTermGroup) -> some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(g.choices, id: \.id) { (c: HireTermChoice) in
                HireChip(title: c.title, on: c.on) { choose(g.id, c.id) }
                    .accessibilityIdentifier("hire-term-\(g.id)-\(c.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.m)
    }

    @ViewBuilder private var known: some View {
        if !summary.claims.isEmpty || !summary.known.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("What you know").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                if !summary.claims.isEmpty { Text(summary.claims).mbText(.caption, color: MB.inkSoft) }
                ForEach(Array(summary.known.enumerated()), id: \.offset) { _, f in
                    Text("\(f.label): \(f.value)").mbText(.caption, color: MB.inkSoft)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension MBTalkRouter {
    static func payTrack(_ s: HireTalkSummary, theirAsk: Double) -> MBPayTrackModel {
        let cur: Currency = s.currency.value
        return MBPayTrackModel(theirAsk: theirAsk / cur.rate, yourOffer: s.shownOffer / cur.rate,
                               range: (s.low / cur.rate)...(s.high / cur.rate),
                               marks: [MBPayTrackModel.Mark(label: "City", value: s.market / cur.rate)], currency: cur.country.currencySymbol)
    }
}

struct HireTalkHost: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var personID: Int
    var onHired: ((Int) -> Void)?
    var request: HireRequest? = nil

    @State private var built: HireRequest?
    @State private var input = HireTalkInput(draft: HireDraft(), offer: nil, acts: 0)
    @State private var latest: HireTalkSummary?
    @State private var outcome: HireOutcome?
    @State private var closed = false
    @State private var showTerms = false
    @State private var showPromises = false
    @State private var offeringFlat = false
    @State private var gone = false
    @State private var picks = 0

    private var flats: CityHireFlats? {
        guard let built, case .worker = built.post else { return nil }
        let company: Int = companyID
        let person: Int = personID
        return store.summary("hire.flats.\(company).\(person)") { (e: GameEngine) -> HireFlatsSummary in
            HireFlatsSummary(flats: e.cityHireFlats(companyID: company, personID: person))
        }?.flats
    }

    private var flatTitle: String? {
        guard flats?.offers.isEmpty == false else { return nil }
        return input.draft.staffFlat == nil ? "Offer a staff flat" : "Staff flat offered"
    }

    var body: some View {
        Group {
            if let latest, built != nil {
                HireOfferPage(summary: latest, outcome: outcome, closed: closed,
                              pick: { (wage: Double) -> Void in offer(wage) }, walk: { dismiss() }, done: { dismiss() }, terms: { showTerms = true })
                    .peopleRoom(companyID)
            } else if gone {
                MBEmptyState.nothingFound(title: "This person is no longer on the market.", action: nil).mbScreen(title: "Hire")
            } else {
                Color.clear
            }
        }
        .mbClearsTabBar { MBGround() }
        .onAppear(perform: build)
        .onChange(of: input) { _, _ in refresh() }
        .navigationDestination(isPresented: $showTerms) {
            if let latest {
                HireTermsPage(summary: latest, draft: input.draft, flatTitle: flatTitle, picks: picks,
                              drag: { (v: Double) -> Void in drag(v) }, send: { sendFromTerms() }, flat: { offeringFlat = true },
                              choose: { (group: String, choice: String) -> Void in set(group, choice) }, promise: { showPromises = true },
                              hearAsk: { hearAsk() })
                    .peopleRoom(companyID)
                    .mbSheet(isPresented: $offeringFlat, title: "Your offer", detent: .page) {
                        StaffFlatOfferPage(companyID: companyID, personID: personID, chosen: input.draft.staffFlat) { (flat: String?, percent: Int) in
                            input.draft.staffFlat = flat
                            input.draft.flatPercent = percent
                            offeringFlat = false
                        }
                        .environment(store)
                    }
                    .mbSheet(isPresented: $showPromises, title: "Promises", detent: .page) {
                        if let o = latest.options {
                            PromiseMaker(options: o, current: input.draft.percent) { (d: StaffPromises.Draft) -> Void in input.draft.promises.append(d) }
                        }
                    }
                    .environment(store)
            }
        }
    }

    private func build() {
        guard built == nil else { return }
        guard let e = store.engine, let p = e.state.people[personID], p.employerID == 0 else {
            gone = true
            return
        }
        let made: HireRequest
        if let request {
            made = request
        } else {
            let named: String? = e.recommendedRoles(companyID: companyID).first(where: { (o: RoleOption) -> Bool in o.id == p.role })?.name
            let title: String = named ?? String(p.role.prefix(1).uppercased() + p.role.dropFirst())
            made = HireRequest(post: .worker(role: p.role), companyID: companyID, personID: personID, roleTitle: title)
        }
        var req: HireRequest = made
        req.joinsInPlace = onHired != nil
        let notify = onHired
        let inner = made.onHired
        let pid: Int = personID
        req.onHired = {
            inner()
            notify?(pid)
        }
        let s: HireTalkSummary = HireTalkSummary.make(e, request: req, input: input)
        guard s.onMarket else {
            gone = true
            return
        }
        built = req
        latest = s
    }

    private func refresh() {
        guard !closed, let built, let e = store.engine else { return }
        let s: HireTalkSummary = HireTalkSummary.make(e, request: built, input: input)
        if s.onMarket { latest = s }
    }

    private func drag(_ v: Double) {
        guard let s = latest else { return }
        let snapped: Double = ((v * s.currency.value.rate) / s.step).rounded() * s.step
        let clamped: Double = min(max(snapped, s.low), s.high)
        if input.offer != clamped {
            MBHaptics.play(.step)
            input.offer = clamped
        }
    }

    private func set(_ group: String, _ choice: String) {
        guard let options = latest?.options else { return }
        var draft: HireDraft = input.draft
        HireTerms.apply(&draft, group: group, choice: choice, options: options)
        input.draft = draft
        input.acts += 1
    }

    private func hearAsk() {
        guard let s = latest, let built else { return }
        let terms: Hiring.Terms = s.terms(input)
        _ = store.act { $0.hearTheirAsk(post: built.post, companyID: built.companyID, personID: built.personID, terms: terms) }
        input.acts += 1
    }

    private func sendFromTerms() {
        showTerms = false
        if let wage = latest?.shownOffer { offer(wage) }
    }

    private func offer(_ wage: Double) {
        guard let built else { return }
        input.offer = wage
        guard let e = store.engine else {
            store.show("No game is loaded.", tone: "warn")
            return
        }
        let s: HireTalkSummary = HireTalkSummary.make(e, request: built, input: input)
        latest = s
        send(wage, built, s)
        picks += 1
    }

    private func send(_ wage: Double, _ req: HireRequest, _ s: HireTalkSummary) {
        let terms: Hiring.Terms = s.terms(input)
        let result: HireOutcome? = store.act { $0.hireOffer(post: req.post, companyID: req.companyID, personID: req.personID, monthlyWage: wage, terms: terms) }
        guard let result else {
            store.show("No game is loaded.", tone: "warn")
            return
        }
        input.acts += 1
        outcome = result
        let cur: Currency = s.currency.value
        let said = HireOutcomeWords.line(result, name: s.name, cur: cur, hourFactor: HireTalkSummary.hourFactor)
        store.outcome(chosen: "Offer \(cur.compact(wage)) a month", result: said.text)
        switch result {
        case .hired:
            closed = true
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            joinLater(req, s, wage)
        case .countered(let amount, _):
            input.offer = amount
            if let e = store.engine { latest = HireTalkSummary.make(e, request: req, input: input) }
        case .refused, .termsRefused, .blocked:
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
        case .walkedAway, .taken:
            closed = true
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
        }
    }

    private func joinLater(_ req: HireRequest, _ s: HireTalkSummary, _ wage: Double) {
        let text: String = "\(req.roleTitle) \u{00B7} \(s.currency.value.compact(wage)) a month"
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            req.onHired()
            if !req.joinsInPlace { postJoinCard(req, s, text) }
        }
    }

    private func postJoinCard(_ req: HireRequest, _ s: HireTalkSummary, _ text: String) {
        let week: Int = store.engine?.state.week ?? 0
        store.events.post(MBEvent(id: "hire-\(req.personID)-\(week)", level: .card, family: .personJoins, title: "\(s.name) joined", text: text, companyID: req.companyID,
                                  face: s.face.map { (f: String) -> MBArtKey in MBArtKey.face(f) }, feel: .personJoin, sound: .personJoin,
                                  link: req.companyID.map { (id: Int) -> NavRoute in .companyAt(id, .staff) }, choices: [], messageID: nil))
    }
}
