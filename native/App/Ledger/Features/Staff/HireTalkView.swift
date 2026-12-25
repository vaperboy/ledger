import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct HireTalkInput: Equatable {
    var draft: HireDraft
    var offer: Double?
    var acts: Int
}

struct KnownFact: Equatable, Sendable {
    var label: String
    var value: String
}

struct CurrencyRef: Equatable, Sendable {
    var value: Currency

    static func == (a: CurrencyRef, b: CurrencyRef) -> Bool {
        a.value.country.currencyCode == b.value.country.currencyCode && a.value.rate == b.value.rate
    }
}

struct HireTalkSummary: ScreenSummary {
    var onMarket: Bool
    var name: String
    var firstName: String
    var face: String?
    var claims: String
    var currency: CurrencyRef
    var currencyCode: String
    var simple: Bool
    var sells: Bool
    var worker: Bool
    var recruits: Bool
    var freeReplacement = false
    var ask: Double?
    var market: Double
    var yours: Double
    var counters: [Double]
    var shownOffer: Double
    var low: Double
    var high: Double
    var step: Double
    var monthlyCost: Double
    var hourlyText: String
    var lifted: Bool
    var problem: String?
    var options: HireDraftOptions?
    var known: [KnownFact]
    var companyName: String
    var day: Int
    var listedAsk: Double = 0
    var chance: Double = 0

    static let hourFactor: Double = StaffModel.fullWeekHours * 52 / 12

    static let simplePicks: [(tier: Int, title: String)] = [(-1, "Below usual"), (0, "The usual"), (1, "Above usual")]

    static func tierWage(market: Double, tier: Int, cur: Currency) -> Double {
        tier == 0 ? market : cur.roundedStep(market * (tier < 0 ? 0.9 : 1.1), about: 500)
    }

    func terms(_ input: HireTalkInput) -> Hiring.Terms {
        input.draft.terms(worker: worker, sells: sells, busy: options?.busyMonths ?? [])
    }

    static func make(_ e: GameEngine, request: HireRequest, input: HireTalkInput) -> HireTalkSummary {
        let cur: Currency = request.companyID.flatMap { (id: Int) -> Currency? in e.state.company(id).map { (co: Company) -> Currency in e.currency(for: co) } } ?? e.homeCurrency
        let code: String = cur.country.currencyCode
        let gone = HireTalkSummary(onMarket: false, name: "", firstName: "", face: nil, claims: "", currency: CurrencyRef(value: cur),
                                   currencyCode: code, simple: false, sells: false, worker: false, recruits: false, ask: nil, market: 0, yours: 0, counters: [], shownOffer: 0,
                                   low: 0, high: 0, step: 1, monthlyCost: 0, hourlyText: "", lifted: false, problem: nil, options: nil, known: [], companyName: "", day: 0)
        guard let person = e.state.people[request.personID], person.employerID == 0,
              let opts = e.hireDraftOptions(post: request.post, companyID: request.companyID, personID: request.personID) else { return gone }
        var worker = false
        if case .worker = request.post { worker = true }
        var sells = false
        if worker, let id = request.companyID, let co = e.state.company(id) {
            sells = PayPlans.eligible(role: person.role, trade: co.type, salesRoles: e.salesRoles)
        }
        let terms: Hiring.Terms = input.draft.terms(worker: worker, sells: sells, busy: opts.busyMonths)
        let problem: String? = e.hireTermsProblem(post: request.post, companyID: request.companyID, personID: request.personID, terms: terms)
        var ask: Double?
        var market: Double
        var yours: Double
        var counters: [Double] = []
        if worker {
            guard let t = e.termsSummary(companyID: request.companyID ?? 0, candidateID: request.personID, terms: terms, offer: nil) else { return gone }
            ask = t.salaryAsk
            market = t.marketPay
            yours = t.yourOffer
            counters = t.counterOptions.map { (o: TermsCounterOption) -> Double in o.monthlyWage }
        } else {
            guard let t = e.hireSalaryTalk(post: request.post, companyID: request.companyID, personID: request.personID, terms: terms, offer: nil) else { return gone }
            ask = t.theirAsk
            market = t.marketPay
            yours = t.yourOffer
        }
        var simple = false
        if let id = request.companyID { simple = !e.staffTermsUnlocked(companyID: id) }
        let shown: Double = input.offer ?? (simple || yours <= 0 ? market : yours)
        let step: Double = cur.stepSize(about: 500)
        let askNow: Double = ask ?? market
        let low: Double = max(step, min(askNow, market) * 0.5)
        let high: Double = max(max(askNow, market) * 1.6, low + step * 4)
        let talk: HireSalaryTalk? = e.hireSalaryTalk(post: request.post, companyID: request.companyID, personID: request.personID, terms: terms, offer: shown)
        var known: [KnownFact] = []
        if worker, let cid = request.companyID, let a = e.applicants(companyID: cid).first(where: { (x: Applicant) -> Bool in x.personID == request.personID }) {
            known.append(KnownFact(label: "CV", value: a.cvImpression))
            known.append(KnownFact(label: "First impression", value: a.seems))
            known.append(KnownFact(label: "References", value: a.referencesChecked ? "Checked" : "Not checked yet"))
            for line in a.trialObservations.prefix(2) { known.append(KnownFact(label: "Trial week", value: line)) }
        }
        var out = HireTalkSummary(onMarket: true, name: person.name, firstName: HireWords.first(person.name), face: person.faceKey,
                               claims: CandidateClaims.line(e, person), currency: CurrencyRef(value: cur), currencyCode: code,
                               simple: simple, sells: sells, worker: worker,
                               recruits: worker && (request.companyID.flatMap { (id: Int) -> Company? in e.state.company(id) }.map(Hiring.chargesRecruitment) ?? false), ask: ask, market: market, yours: yours, counters: counters, shownOffer: shown,
                               low: low, high: high, step: step, monthlyCost: talk?.monthlyEmployerCost ?? 0,
                               hourlyText: talk.map { (t: HireSalaryTalk) -> String in HireWords.hourly(t.hourlyWage, cur) } ?? "",
                               lifted: talk?.liftedToMinimum ?? false, problem: problem, options: opts, known: known,
                               companyName: request.companyID.flatMap { (id: Int) -> String? in e.state.company(id)?.name } ?? "", day: e.state.day)
        if let cid = request.companyID { out.freeReplacement = e.freeReplacements(companyID: cid, role: person.role) > 0 }
        let preview: Double? = worker ? request.companyID.flatMap { (cid: Int) -> Double? in e.applicantAskPreview(personID: request.personID, companyID: cid)?.ask } : nil
        out.listedAsk = ask ?? preview ?? person.askingMonthlyWage
        out.chance = e.hireYesChance(post: request.post, companyID: request.companyID, personID: request.personID, monthlyWage: shown, terms: terms) ?? 0
        return out
    }
}

struct HireTermChoice: Equatable {
    var id: String
    var title: String
    var on: Bool
}

struct HireTermGroup: Equatable {
    var id: String
    var title: String
    var current: String
    var choices: [HireTermChoice]
}

enum HireTerms {
    static func has(_ o: HireDraftOptions, _ field: String) -> Bool { o.fields.contains(field) }

    static func basisTitle(_ p: HireDraft.Pay, _ o: HireDraftOptions) -> String {
        if p == .usual { return "Usual" }
        let wantFix: Bool = p == .fix
        return o.payBases.first { (b: HireOption) -> Bool in (b.id == "fix") == wantFix }?.title ?? p.rawValue
    }

    static func percentText(_ v: Double) -> String { "\(Figures.percentPoints(v, decimals: 0))" }

    static func groups(_ s: HireTalkSummary, _ d: HireDraft) -> [HireTermGroup] {
        guard let o = s.options else { return [] }
        var out: [HireTermGroup] = []
        let kinds: [HireOption] = o.contractKinds
        if has(o, "contractType"), !kinds.isEmpty {
            out.append(HireTermGroup(id: "kind", title: "Contract", current: kinds.first { (k: HireOption) -> Bool in k.id == d.kind.rawValue }?.title ?? d.kind.rawValue,
                                     choices: kinds.map { (k: HireOption) -> HireTermChoice in HireTermChoice(id: k.id, title: k.title, on: k.id == d.kind.rawValue) }))
            let bases: [HireDraft.Pay] = [.usual] + o.payBases.map { (b: HireOption) -> HireDraft.Pay in b.id == "fix" ? .fix : .hour }
            out.append(HireTermGroup(id: "basis", title: "Pay basis", current: basisTitle(d.pay, o),
                                     choices: bases.map { (p: HireDraft.Pay) -> HireTermChoice in HireTermChoice(id: p.rawValue, title: basisTitle(p, o), on: p == d.pay) }))
        }
        if has(o, "percent"), !o.percents.isEmpty {
            out.append(HireTermGroup(id: "hours", title: "Hours", current: HireWords.hours(d.percent / 100 * StaffModel.fullWeekHours),
                                     choices: o.percents.map { (v: Double) -> HireTermChoice in HireTermChoice(id: "\(Int(saturating: v))", title: percentText(v), on: abs(v - d.percent) < 0.01) }))
        }
        if d.kind == .temporary {
            out.append(HireTermGroup(id: "weeks", title: "Weeks", current: "Ends after \(HireWords.weeksText(d.weeks))",
                                     choices: [HireTermChoice(id: "shorter", title: "Shorter", on: false), HireTermChoice(id: "longer", title: "Longer", on: false)]))
        }
        if d.kind == .seasonal {
            var choices: [HireTermChoice] = o.seasons.map { (x: HireOption) -> HireTermChoice in HireTermChoice(id: x.id, title: x.title, on: d.seasonIDs.contains(x.id)) }
            choices.append(HireTermChoice(id: "year", title: "Every year", on: d.seasonCount == 0))
            choices.append(HireTermChoice(id: "once", title: "This season", on: d.seasonCount == 1))
            let names: [String] = choices.filter { (c: HireTermChoice) -> Bool in c.on }.map { (c: HireTermChoice) -> String in c.title }
            out.append(HireTermGroup(id: "seasons", title: "Seasons", current: names.isEmpty ? "Usual" : names.joined(separator: ", "), choices: choices))
        }
        if s.sells {
            out.append(HireTermGroup(id: "plan", title: "Sales pay", current: d.plan.rawValue,
                                     choices: HireDraft.Plan.allCases.map { (p: HireDraft.Plan) -> HireTermChoice in HireTermChoice(id: p.rawValue, title: p.rawValue, on: p == d.plan) }))
            if d.plan != .salary {
                let rates: [Double] = [0.0] + PayPlans.rateSteps
                out.append(HireTermGroup(id: "rate", title: "Commission share", current: d.rate == 0 ? "Usual" : percentText(d.rate * 100),
                                         choices: rates.map { (r: Double) -> HireTermChoice in
                                             HireTermChoice(id: "\(r)", title: r == 0 ? "Usual" : percentText(r * 100), on: abs(d.rate - r) < 0.0001)
                                         }))
            }
        }
        if has(o, "benefits") {
            if !o.bonusPlans.isEmpty {
                out.append(HireTermGroup(id: "bonus", title: "Bonus plan", current: o.bonusPlans.first { (p: HireOption) -> Bool in p.id == d.bonusPlan }?.title ?? "None",
                                         choices: [HireTermChoice(id: "none", title: "None", on: d.bonusPlan == nil)]
                                            + o.bonusPlans.map { (p: HireOption) -> HireTermChoice in HireTermChoice(id: p.id, title: p.title, on: d.bonusPlan == p.id) }))
            }
            if !o.expenses.isEmpty {
                let on: [String] = o.expenses.filter { (x: HireOption) -> Bool in d.expenses.contains(x.id) }.map { (x: HireOption) -> String in x.title }
                out.append(HireTermGroup(id: "expenses", title: "Expenses paid", current: on.isEmpty ? "None" : on.joined(separator: ", "),
                                         choices: o.expenses.map { (x: HireOption) -> HireTermChoice in HireTermChoice(id: x.id, title: x.title, on: d.expenses.contains(x.id)) }))
            }
            if has(o, "vehicle"), o.canUseOwnCar {
                out.append(HireTermGroup(id: "vehicle", title: "Vehicle", current: d.ownCar ? "Own car, mileage paid" : "No car deal",
                                         choices: [HireTermChoice(id: "none", title: "No car deal", on: !d.ownCar), HireTermChoice(id: "own", title: "Own car, mileage paid", on: d.ownCar)]))
            }
        }
        if has(o, "expectations"), !o.expectations.isEmpty {
            let on: [String] = o.expectations.filter { (x: HireOption) -> Bool in d.expectations.contains(x.id) }.map { (x: HireOption) -> String in x.title }
            out.append(HireTermGroup(id: "expect", title: "What you expect", current: on.isEmpty ? "Nothing" : on.joined(separator: ", "),
                                     choices: o.expectations.map { (x: HireOption) -> HireTermChoice in HireTermChoice(id: x.id, title: x.title, on: d.expectations.contains(x.id)) }))
        }
        if has(o, "promises"), !o.promiseKinds.isEmpty {
            out.append(HireTermGroup(id: "promises", title: "Promises", current: d.promises.isEmpty ? "None made" : "\(d.promises.count) made", choices: []))
        }
        return out
    }

    static func toggle(_ set: inout Set<String>, _ id: String) {
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
    }

    static func apply(_ d: inout HireDraft, group: String, choice: String, options o: HireDraftOptions) {
        switch group {
        case "kind": if let k = HireDraft.Kind(rawValue: choice) { d.kind = k }
        case "basis": if let p = HireDraft.Pay(rawValue: choice) { d.pay = p }
        case "hours": if let v = Double(choice) { d.percent = v }
        case "weeks": d.weeks = min(o.temporaryWeekRange.upperBound, max(o.temporaryWeekRange.lowerBound, d.weeks + (choice == "longer" ? 4 : -4)))
        case "seasons":
            if choice == "year" { d.seasonCount = 0 } else if choice == "once" { d.seasonCount = 1 } else { toggle(&d.seasonIDs, choice) }
        case "plan": if let p = HireDraft.Plan(rawValue: choice) { d.plan = p }
        case "rate": if let r = Double(choice) { d.rate = r }
        case "bonus": d.bonusPlan = choice == "none" ? nil : choice
        case "expenses": toggle(&d.expenses, choice)
        case "vehicle": d.ownCar = choice == "own"
        case "expect": toggle(&d.expectations, choice)
        default: break
        }
    }
}

extension MBTalkRouter {
    static func hireTalkID(_ request: HireRequest) -> String { "hire.\(request.companyID ?? 0).\(request.personID)" }

    static func hireTalk(_ s: HireTalkSummary, request: HireRequest, history: [HireLine]) -> MBTalk {
        let cur: Currency = s.currency.value
        let id: String = hireTalkID(request)
        let party = MBTalkParty(name: s.name, role: request.roleTitle, face: s.face.map { (f: String) -> MBArtKey in MBArtKey.face(f) })
        let symbol: String = cur.country.currencySymbol
        func theirs(_ key: String, _ text: String) -> MBChatMessage {
            MBChatMessage(id: "\(id).\(key)", kind: .theirs, sender: party, text: text, day: s.day)
        }
        var messages: [MBChatMessage] = [theirs("hello", "Hello. I saw the opening for \(request.roleTitle.lowercased()). \(s.claims)")]
        var figures: [MBChatFigure] = []
        if let ask = s.ask { figures.append(MBChatFigure(label: "Asks", value: ask / cur.rate, currency: symbol)) }
        figures.append(MBChatFigure(label: "City average", value: s.market / cur.rate, currency: symbol))
        messages.append(MBChatMessage(id: "\(id).figures", kind: .figures, figures: figures, day: s.day))
        let cv: [String] = s.known.filter { (f: KnownFact) -> Bool in f.label == "CV" || f.label == "First impression" }.map { (f: KnownFact) -> String in f.value }
        let rest: [String] = s.known.filter { (f: KnownFact) -> Bool in f.label != "CV" && f.label != "First impression" }.map { (f: KnownFact) -> String in "\(f.label): \(f.value)" }
        if !cv.isEmpty { messages.append(theirs("known.0", cv.joined(separator: ". "))) }
        if !rest.isEmpty { messages.append(theirs("known.1", "In their words: " + rest.joined(separator: ". "))) }
        messages.append(MBChatMessage(id: "\(id).track", kind: .payTrack, payTrack: payTrack(s, theirAsk: s.ask ?? s.market), day: s.day))
        messages.append(theirs("offering", "What are you offering?"))
        for line in history {
            messages.append(MBChatMessage(id: "\(id).h.\(line.id.uuidString)", kind: line.mine ? .yours : .theirs, sender: line.mine ? nil : party, text: line.text, day: s.day))
        }
        return MBTalk(id: id, kind: .hiring, party: party, title: "Hire \(s.firstName)", status: .needsAnswer, messages: messages, options: hireOptions(s))
    }

    static func payTrack(_ s: HireTalkSummary, theirAsk: Double) -> MBPayTrackModel {
        let cur: Currency = s.currency.value
        return MBPayTrackModel(theirAsk: theirAsk / cur.rate, yourOffer: s.shownOffer / cur.rate,
                               range: (s.low / cur.rate)...(s.high / cur.rate),
                               marks: [MBPayTrackModel.Mark(label: "City", value: s.market / cur.rate)], currency: cur.country.currencySymbol)
    }

    static func hireOptions(_ s: HireTalkSummary) -> [MBChatOption] {
        let cur: Currency = s.currency.value
        var out: [MBChatOption] = []
        var consequence: String = "Costs you \(cur.compact(s.monthlyCost)) a month in all, \(s.hourlyText) an hour"
        if s.lifted { consequence += ". Lifted to the minimum wage." }
        out.append(MBChatOption(id: "offer", title: "Offer \(cur.compact(s.shownOffer)) a month", consequence: consequence, role: .positive, blockedReason: s.problem))
        if let ask = s.ask {
            let middle: Double = ((ask + s.market) / 2).rounded()
            out.append(MBChatOption(id: "middle", title: "Meet in the middle \u{00B7} \(cur.compact(middle))", consequence: "\(cur.compact(middle)) a month", role: .positive, blockedReason: s.problem))
        }
        out.append(MBChatOption(id: "market", title: "Offer the going rate \u{00B7} \(cur.compact(s.market))", consequence: "\(cur.compact(s.market)) a month", role: .positive, blockedReason: s.problem))
        if s.ask == nil { out.append(MBChatOption(id: "ask", title: "Hear their ask", role: .neutral)) }
        out.append(MBChatOption(id: "terms", title: "Change the terms", role: .neutral))
        out.append(MBChatOption(id: "walk", title: "Walk away", role: .refusal))
        return out
    }

    static func hireGroupOptions(_ s: HireTalkSummary, draft: HireDraft) -> [MBChatOption] {
        var out: [MBChatOption] = HireTerms.groups(s, draft).map { (g: HireTermGroup) -> MBChatOption in
            MBChatOption(id: "group.\(g.id)", title: g.title, consequence: g.current, role: .neutral)
        }
        out.append(MBChatOption(id: "back", title: "Back to the offer", role: .postpone))
        return out
    }

    static func hireChoiceOptions(_ s: HireTalkSummary, draft: HireDraft, group: String) -> [MBChatOption] {
        var out: [MBChatOption] = []
        if let g = HireTerms.groups(s, draft).first(where: { (x: HireTermGroup) -> Bool in x.id == group }) {
            out = g.choices.map { (c: HireTermChoice) -> MBChatOption in
                MBChatOption(id: "set.\(g.id).\(c.id)", title: c.title, consequence: c.on ? "Current choice" : "", role: .neutral)
            }
        }
        out.append(MBChatOption(id: "groups", title: "Back to the terms", role: .postpone))
        return out
    }

    static func hireOfferMessage(id: String, kind: String, amount: Double, s: HireTalkSummary, draft: HireDraft, decision: MBChatOffer.Decision?) -> MBChatMessage {
        let cur: Currency = s.currency.value
        var details: [MBChatOffer.Detail] = []
        if s.recruits { details.append(MBChatOffer.Detail(label: "One-off hiring cost", value: s.freeReplacement ? "Free replacement" : cur.compact(Hiring.recruitmentFee(monthlyWage: amount)))) }
        if let o = s.options, HireTerms.has(o, "contractType") {
            details.append(MBChatOffer.Detail(label: "Contract", value: o.contractKinds.first { (k: HireOption) -> Bool in k.id == draft.kind.rawValue }?.title ?? draft.kind.rawValue))
            if draft.pay != .usual { details.append(MBChatOffer.Detail(label: "Pay basis", value: HireTerms.basisTitle(draft.pay, o))) }
        }
        if !draft.promises.isEmpty { details.append(MBChatOffer.Detail(label: "Promises", value: "\(draft.promises.count) made")) }
        let offer = MBChatOffer(kindLine: kind, amount: amount / cur.rate, symbol: cur.country.currencySymbol, unit: "a month", details: Array(details.prefix(4)), decision: decision)
        return MBChatMessage(id: id, kind: .offer, offer: offer, day: s.day)
    }

    static func step(for result: HireOutcome, summary s: HireTalkSummary, base: String, party: MBTalkParty, reply: String, options: [MBChatOption]) -> MBTalkStep {
        let said = MBChatMessage(id: "\(base).t", kind: .theirs, sender: party, text: reply, day: s.day)
        switch result {
        case .hired, .countered:
            return MBTalkStep(messages: [said], options: options, status: .needsAnswer)
        case .refused, .termsRefused, .blocked:
            let line = MBChatMessage(id: "\(base).s", kind: .system, text: "They turned the offer down", day: s.day)
            let retry = [MBChatOption(id: "retry", title: "Try a better offer", role: .neutral), MBChatOption(id: "walk", title: "Walk away", role: .refusal)]
            return MBTalkStep(messages: [said, line], options: retry, status: .needsAnswer)
        case .walkedAway, .taken:
            let line = MBChatMessage(id: "\(base).s", kind: .system, text: "\(s.firstName) is no longer available", day: s.day)
            return MBTalkStep(messages: [said, line], options: [], status: .closed)
        }
    }
}

struct HireOfferPage: View {
    var summary: HireTalkSummary
    var outcome: HireOutcome?
    var closed: Bool
    var picks: Int
    var flatTitle: String?
    var pick: (Double) -> Void
    var drag: (Double) -> Void
    var send: () -> Void
    var walk: () -> Void
    var flat: () -> Void
    var done: () -> Void
    var terms: (() -> Void)? = nil
    @State private var more = false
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
            cards
            if summary.recruits {
                Text(summary.freeReplacement ? "Free replacement, no hiring cost" : "Plus \(cur.amount(Hiring.recruitmentFee(monthlyWage: summary.market))) once to hire")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Button("Walk away", action: walk)
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("hire-talk-walk")
            Button(more ? "Fewer choices" : "More choices") { withAnimation(MBMotion.fade) { more.toggle() } }
                .buttonStyle(MBQuietButtonStyle(textOnly: true))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("hire-talk-more")
            if more { extras }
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
            send()
        } label: {
            VStack(spacing: MB.Space.xs) {
                Text(title).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                Text(cur.amount(wage)).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.vertical, MB.Space.m)
            .padding(.horizontal, MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.well))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(summary.problem != nil)
        .accessibilityLabel("\(title). \(cur.amount(wage)) a month")
        .accessibilityIdentifier("chat-answer-\(n)")
    }

    private var extras: some View {
        VStack(spacing: MB.Space.l) {
            MBPayTalk(track: MBTalkRouter.payTrack(summary, theirAsk: summary.listedAsk)) { (v: Double) -> Void in drag(v) }
                .id(picks)
            VStack(spacing: MB.Space.xxs) {
                Text(cur.amount(summary.shownOffer)).mbText(.pageTitle).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityIdentifier("hire-talk-pay")
                Text("a month").mbText(.caption, color: MB.inkSoft)
                Text("Costs you \(cur.amount(summary.monthlyCost)) a month in all").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                if summary.lifted { Text("Lifted to the minimum wage.").mbText(.caption, color: MB.caution) }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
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
            if !summary.claims.isEmpty { Text(summary.claims).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            PeopleWideButton(title: "Send the offer", primary: false, disabled: summary.problem != nil, id: "hire-talk-send", action: send)
            if let flatTitle {
                Button(flatTitle, action: flat)
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("hire-staff-flat")
            }
            if let terms {
                Button("Change the terms", action: terms)
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .accessibilityIdentifier("hire-talk-change-terms")
            }
        }
    }
}

enum HireTalkMode: Equatable {
    case main
    case groups
    case group(String)
    case closed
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
    @State private var talk: MBTalk?
    @State private var live: MBTalk?
    @State private var latest: HireTalkSummary?
    @State private var mode = HireTalkMode.main
    @State private var offers: [MBChatMessage] = []
    @State private var showPromises = false
    @State private var offeringFlat = false
    @State private var gone = false
    @State private var offerPage = false
    @State private var outcome: HireOutcome?
    @State private var picks = 0

    private var flats: CityHireFlats? {
        guard let built, case .worker = built.post else { return nil }
        let company: Int = companyID
        let person: Int = personID
        return store.summary("hire.flats.\(company).\(person)") { (e: GameEngine) -> HireFlatsSummary in
            HireFlatsSummary(flats: e.cityHireFlats(companyID: company, personID: person))
        }?.flats
    }

    var body: some View {
        Group {
            if offerPage, let latest, let built {
                HireOfferPage(summary: latest, outcome: outcome, closed: mode == .closed, picks: picks,
                              flatTitle: flats?.offers.isEmpty == false ? (input.draft.staffFlat == nil ? "Offer a staff flat" : "Staff flat offered") : nil,
                              pick: { (wage: Double) -> Void in choose(wage) }, drag: { (v: Double) -> Void in drag(v) },
                              send: { offerNow(built) }, walk: { walkAway() }, flat: { offeringFlat = true }, done: { dismiss() },
                              terms: latest.simple ? nil : { showTerms(built) })
                    .peopleRoom(companyID)
            } else if let talk, let built {
                TalkScreen(talk: talk, branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in answer(o, built) },
                                                          trackMoved: { (_: String, v: Double) -> Void in drag(v) }), live: live)
            } else if gone {
                MBEmptyState.nothingFound(title: "This person is no longer on the market.", action: nil).mbScreen(title: "Hire")
            } else {
                Color.clear
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !offerPage, let flats, !flats.offers.isEmpty {
                Button(input.draft.staffFlat == nil ? "Offer a staff flat" : "Staff flat offered") { offeringFlat = true }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(minHeight: MB.Space.touch)
                    .accessibilityIdentifier("hire-staff-flat")
            }
        }
        .mbClearsTabBar { MBGround() }
        .coachAnchor(.hireTalk)
        .onAppear(perform: build)
        .mbSheet(isPresented: $offeringFlat, title: "Your offer", detent: .page) {
            StaffFlatOfferPage(companyID: companyID, personID: personID, chosen: input.draft.staffFlat) { (flat: String?, percent: Int) in
                input.draft.staffFlat = flat
                input.draft.flatPercent = percent
                offeringFlat = false
            }
            .environment(store)
        }
        .task(id: input) { await refresh() }
        .mbSheet(isPresented: $showPromises, title: "Promises", detent: .page) {
            if let o = latest?.options {
                PromiseMaker(options: o, current: input.draft.percent) { (d: StaffPromises.Draft) -> Void in input.draft.promises.append(d) }
            }
        }
    }

    private func build() {
        guard talk == nil else { return }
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
        offerPage = s.simple || req.post == .manager
        let t: MBTalk = MBTalkRouter.hireTalk(s, request: req, history: [])
        talk = t
        store.talks.upsert(t)
    }

    private func refresh() async {
        try? await Task.sleep(for: .milliseconds(50))
        guard !Task.isCancelled, mode == .main, let built, let e = store.engine else { return }
        let s: HireTalkSummary = HireTalkSummary.make(e, request: built, input: input)
        guard s.onMarket else { return }
        latest = s
        var next: MBTalk = MBTalkRouter.hireTalk(s, request: built, history: [])
        next.messages += offers
        live = next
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

    private func mainStep(_ messages: [MBChatMessage], _ req: HireRequest) -> MBTalkStep {
        guard let e = store.engine else { return MBTalkStep(messages: messages, options: [], status: .closed) }
        let s: HireTalkSummary = HireTalkSummary.make(e, request: req, input: input)
        latest = s
        mode = .main
        return MBTalkStep(messages: messages, options: MBTalkRouter.hireOptions(s), status: .needsAnswer)
    }

    private func settle(_ step: MBTalkStep) -> MBTalkStep {
        if var t = talk {
            t.messages += step.messages
            t.options = step.options
            t.status = step.status
            talk = t
            store.talks.upsert(t)
        }
        return step
    }

    private func pushOffer(_ message: MBChatMessage) {
        offers = offers.map { (m: MBChatMessage) -> MBChatMessage in
            var d: MBChatMessage = m
            d.offer?.decision = .countered
            return d
        }
        offers.append(message)
    }

    private func answer(_ o: MBChatOption, _ req: HireRequest) -> MBTalkStep? {
        guard let e = store.engine else {
            store.show("No game is loaded.", tone: "warn")
            return nil
        }
        let id: String = MBTalkRouter.hireTalkID(req)
        let base: String = "\(id).r\(input.acts)"
        let s: HireTalkSummary = HireTalkSummary.make(e, request: req, input: input)
        latest = s
        let party = MBTalkParty(name: s.name, role: req.roleTitle, face: s.face.map { (f: String) -> MBArtKey in MBArtKey.face(f) })
        switch o.id {
        case "walk":
            walkAway()
            return nil
        case "terms", "groups":
            mode = .groups
            return settle(MBTalkStep(messages: [], options: MBTalkRouter.hireGroupOptions(s, draft: input.draft), status: .needsAnswer))
        case "back", "retry":
            return settle(mainStep([], req))
        case "ask":
            let terms: Hiring.Terms = s.terms(input)
            let amount: Double? = store.act { $0.hearTheirAsk(post: req.post, companyID: req.companyID, personID: req.personID, terms: terms) } ?? nil
            input.acts += 1
            var lines: [MBChatMessage] = []
            if let amount {
                let text: String = "I would want about \(HireWords.hourly(amount / HireTalkSummary.hourFactor, s.currency.value)) an hour for this."
                lines.append(MBChatMessage(id: "\(base).t", kind: .theirs, sender: party, text: text, day: s.day))
            }
            return settle(mainStep(lines, req))
        default:
            break
        }
        if o.id.hasPrefix("group.") {
            let group: String = String(o.id.dropFirst(6))
            if group == "promises" {
                showPromises = true
                return settle(MBTalkStep(messages: [], options: MBTalkRouter.hireGroupOptions(s, draft: input.draft), status: .needsAnswer))
            }
            mode = .group(group)
            return settle(MBTalkStep(messages: [], options: MBTalkRouter.hireChoiceOptions(s, draft: input.draft, group: group), status: .needsAnswer))
        }
        if o.id.hasPrefix("set.") {
            let parts: [String] = o.id.split(separator: ".", maxSplits: 2).map(String.init)
            guard parts.count == 3, let opts = s.options else { return settle(mainStep([], req)) }
            var draft: HireDraft = input.draft
            HireTerms.apply(&draft, group: parts[1], choice: parts[2], options: opts)
            input.draft = draft
            input.acts += 1
            let groupTitle: String = HireTerms.groups(s, draft).first { (g: HireTermGroup) -> Bool in g.id == parts[1] }?.title ?? parts[1]
            let line = MBChatMessage(id: "\(base).s", kind: .system, text: "Terms: \(groupTitle), \(o.title.lowercased())", day: s.day)
            let fresh: HireTalkSummary = HireTalkSummary.make(e, request: req, input: input)
            let card: MBChatMessage = MBTalkRouter.hireOfferMessage(id: "\(base).o", kind: "Your offer to \(s.firstName)", amount: fresh.shownOffer, s: fresh, draft: draft, decision: nil)
            pushOffer(card)
            return settle(mainStep([line, card], req))
        }
        var wage: Double = s.shownOffer
        if o.id == "middle", let ask = s.ask { wage = ((ask + s.market) / 2).rounded() }
        if o.id == "market" { wage = s.market }
        return settle(send(wage, req, s, base, party))
    }

    private func showTerms(_ req: HireRequest) {
        guard let e = store.engine else { return }
        let s: HireTalkSummary = HireTalkSummary.make(e, request: req, input: input)
        latest = s
        mode = .groups
        _ = settle(MBTalkStep(messages: [], options: MBTalkRouter.hireGroupOptions(s, draft: input.draft), status: .needsAnswer))
        offerPage = false
    }

    private func walkAway() {
        mode = .closed
        if var t = talk {
            t.options = []
            t.status = .closed
            store.talks.upsert(t)
        }
        dismiss()
    }

    private func choose(_ wage: Double) {
        input.offer = wage
        if let e = store.engine, let built { latest = HireTalkSummary.make(e, request: built, input: input) }
        picks += 1
    }

    private func offerNow(_ req: HireRequest) {
        guard let e = store.engine else {
            store.show("No game is loaded.", tone: "warn")
            return
        }
        let s: HireTalkSummary = HireTalkSummary.make(e, request: req, input: input)
        latest = s
        let base: String = "\(MBTalkRouter.hireTalkID(req)).r\(input.acts)"
        let party = MBTalkParty(name: s.name, role: req.roleTitle, face: s.face.map { (f: String) -> MBArtKey in MBArtKey.face(f) })
        _ = settle(send(s.shownOffer, req, s, base, party))
        picks += 1
    }

    private func send(_ wage: Double, _ req: HireRequest, _ s: HireTalkSummary, _ base: String, _ party: MBTalkParty) -> MBTalkStep {
        let terms: Hiring.Terms = s.terms(input)
        let result: HireOutcome? = store.act { $0.hireOffer(post: req.post, companyID: req.companyID, personID: req.personID, monthlyWage: wage, terms: terms) }
        guard let result else {
            store.show("No game is loaded.", tone: "warn")
            return MBTalkStep(messages: [], options: MBTalkRouter.hireOptions(s), status: .needsAnswer)
        }
        input.acts += 1
        outcome = result
        let cur: Currency = s.currency.value
        let said = HireOutcomeWords.line(result, name: s.name, cur: cur, hourFactor: HireTalkSummary.hourFactor)
        store.outcome(chosen: "Offer \(cur.compact(wage)) a month", result: said.text)
        switch result {
        case .hired:
            mode = .closed
            var step: MBTalkStep = MBTalkRouter.step(for: result, summary: s, base: base, party: party, reply: said.text, options: [])
            step.messages.append(MBTalkRouter.hireOfferMessage(id: "\(base).o", kind: "Your offer to \(s.firstName)", amount: wage, s: s, draft: input.draft, decision: .signed))
            if let line = store.engine.flatMap({ (e: GameEngine) -> String? in HireStart.line(e, companyID: req.companyID, personID: req.personID) }) {
                step.messages.append(MBChatMessage(id: "\(base).start", kind: .system, text: line, day: s.day))
            }
            step.status = .resolved
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            joinLater(req, s, wage)
            return step
        case .countered(let amount, _):
            input.offer = amount
            var fresh: HireTalkSummary = s
            if let e = store.engine { fresh = HireTalkSummary.make(e, request: req, input: input) }
            latest = fresh
            mode = .main
            var step: MBTalkStep = MBTalkRouter.step(for: result, summary: fresh, base: base, party: party, reply: said.text, options: MBTalkRouter.hireOptions(fresh))
            let card: MBChatMessage = MBTalkRouter.hireOfferMessage(id: "\(base).o", kind: "Their counter to you", amount: amount, s: fresh, draft: input.draft, decision: nil)
            pushOffer(card)
            step.messages.append(card)
            return step
        case .refused, .termsRefused, .blocked:
            mode = .main
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
            return MBTalkRouter.step(for: result, summary: s, base: base, party: party, reply: said.text, options: [])
        case .walkedAway, .taken:
            mode = .closed
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
            return MBTalkRouter.step(for: result, summary: s, base: base, party: party, reply: said.text, options: [])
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
