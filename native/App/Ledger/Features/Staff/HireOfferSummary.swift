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
