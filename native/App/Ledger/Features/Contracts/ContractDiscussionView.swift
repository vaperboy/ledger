import SwiftUI
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Simulation

struct ContractTalkInput: Equatable {
    var topic: ContractTalk.Topic = .payRise
    var choice: String = ""
    var percent: Double = 0.06
    var pay: Double = 0
    var hours: Double = 30
    var workPercent: Double = 100
    var rate: Double = 0.05
    var weeks: Int = 0
    var authority: Int = 1
    var acts: Int = 0
    var chosen: Bool = false

    static func isExtra(_ t: ContractTalk.Topic) -> Bool { t == .bonus || t == .benefits }

    static func seed(_ e: GameEngine, companyID: Int, personID: Int, startTopic: ContractTalk.Topic?) -> ContractTalkInput {
        var i = ContractTalkInput()
        guard let co = e.state.company(companyID) else { return i }
        let talk = e.contractTalk(personID: personID)
        i.topic = startTopic ?? talk?.proposal.topic ?? .payRise
        if !e.staffTermsUnlocked(companyID: companyID), isExtra(i.topic), talk?.proposal.topic != i.topic { i.topic = .payRise }
        if let m = e.state.staff(of: co).first(where: { $0.id == personID }) { i.hours = m.weeklyHours ?? 30 }
        if let c = e.employmentContract(companyID: companyID, personID: personID) { i.workPercent = max(10, min(100, c.workingPercent.rounded())) }
        if let t = talk {
            if t.proposal.topic == .payRise { i.percent = max(0.005, t.proposal.amount) }
            if t.proposal.topic == .hours { i.hours = t.proposal.amount }
            if t.proposal.topic == .promotion { i.pay = t.proposal.amount; i.authority = t.proposal.terms.authority; i.choice = t.proposal.choice }
        }
        if talk?.proposal.topic != i.topic || i.choice.isEmpty { i.retopic(i.topic, e, companyID: companyID, personID: personID) }
        else if i.topic == .hours { i.choice = talk?.proposal.choice ?? "hours" }
        i.chosen = startTopic != nil || talk != nil
        return i
    }

    mutating func retopic(_ t: ContractTalk.Topic, _ e: GameEngine, companyID: Int, personID: Int) {
        topic = t
        let options = e.contractChoices(companyID: companyID, personID: personID, topic: t)
        choice = options.first?.id ?? ""
        if t == .promotion, let ask = options.first?.amount { pay = ask }
        if t == .bonus, let co = e.state.company(companyID) {
            rate = co.managerID == personID ? max(0.05, e.state.managerProfitShare(ofBusiness: co.id)) : max(0.02, e.state.staff(of: co).first { $0.id == personID }?.commissionRate ?? 0.05)
        }
    }

    func proposal(_ choices: [ContractTalk.Choice]) -> ContractTalk.Proposal {
        switch topic {
        case .payRise: return .init(.payRise, amount: percent)
        case .promotion: return .init(.promotion, amount: pay, choice: choice, terms: .init(authority: authority))
        case .hours: return .init(.hours, amount: choice == "percent" ? workPercent : hours, choice: choice.isEmpty ? "percent" : choice)
        case .payBasis: return .init(.payBasis, amount: (choice == "mix" || choice == "com") ? rate : 0, choice: choice)
        case .bonus: return choice.hasPrefix("plan:") ? .init(.bonus, choice: choice) : .init(.bonus, amount: rate)
        case .term: return .init(.term, choice: choice)
        case .benefits:
            let on = choices.first { $0.id == choice }?.on ?? false
            return .init(.benefits, amount: on ? 0 : 1, choice: choice)
        case .notice: return .init(.notice, amount: Double(weeks))
        case .move: return .init(.move, choice: choice)
        }
    }
}

struct PreviewRows: Equatable, Sendable {
    var blocked = ""
    var costBefore = 0.0
    var costAfter = 0.0
    var costPerMonth = 0.0
    var costPerYear = 0.0
    var hoursBefore = 0.0
    var hoursAfter = 0.0
    var monthText = ""
    var yearText = ""
    var mayRefuse = false
    var reaction: String?
    var declineReaction: String?
    var declineBad = false
    var notes: [String] = []

    init() {}

    init(_ c: ContractTalk.Consequences, _ cur: Currency) {
        func signed(_ v: Double) -> String { (v > 0 ? "+" : "") + cur.compact(v) }
        blocked = c.blocked
        costBefore = c.costBefore
        costAfter = c.costAfter
        costPerMonth = c.costPerMonth
        costPerYear = c.costPerYear
        hoursBefore = c.hoursBefore
        hoursAfter = c.hoursAfter
        monthText = signed(c.costPerMonth) + " a month"
        yearText = signed(c.costPerYear) + " a year"
        mayRefuse = c.mayRefuse
        reaction = c.quitRiskAfter.map { $0.words }
        declineReaction = c.quitRiskIfDeclined.map { $0.words }
        declineBad = c.quitRiskIfDeclined.map { $0 != .unlikely } ?? false
        var n: [String] = []
        if !c.payrollImpact.isEmpty { n.append(c.payrollImpact) }
        if !c.operationalImpact.isEmpty { n.append(c.operationalImpact) }
        n += c.lines
        n += c.peers
        n += c.labour
        n += c.risks
        notes = n.map { $0 }
    }
}

struct ContractTalkSummary: ScreenSummary {
    struct Request: Equatable, Sendable {
        var topic: ContractTalk.Topic = .payRise
        var amount = 0.0
        var offered = 0.0
        var reason = ""
        var delayUntil = 0
        var isRequest = false
        var isFinal = false
        var figureText = ""
    }

    struct Row: Equatable, Sendable, Identifiable {
        var id: String
        var label: String
        var value: String
        var sub: String
    }

    struct BenefitChoice: Equatable, Sendable {
        var id: String
        var title: String
    }

    var input = ContractTalkInput()
    var isEmployee = false
    var name = ""
    var firstName = ""
    var face: MBArtKey?
    var isManager = false
    var roleLine = ""
    var currencySymbolText = ""
    var symbol = ""
    var rate = 1.0
    var pay = 0.0
    var payNow = ""
    var hoursNow = 0.0
    var workPercentNow = 100.0
    var hoursLine = ""
    var handlerLine = ""
    var request: Request?
    var topics: [ContractTalk.TopicInfo] = []
    var choices: [ContractTalk.Choice] = []
    var preview = PreviewRows()
    var requestPreview: PreviewRows?
    var blocked = ""
    var contract: [Row] = []
    var history: [Row] = []
    var promiseBenefits: [BenefitChoice] = []
    var termsOpen = false
    var hasHandler = false
    var partWay: [Double] = []
    var partWayTitles: [String] = []

    static func make(_ e: GameEngine, companyID: Int, personID: Int, input: ContractTalkInput) -> ContractTalkSummary {
        var r = ContractTalkSummary()
        r.input = input
        guard let co = e.state.company(companyID), let n = e.state.people[personID],
              co.managerID == personID || e.state.staff(of: co).contains(where: { $0.id == personID }) else { return r }
        r.isEmployee = true
        let cur = e.currency(for: co)
        let isManager = co.managerID == personID
        let m = e.state.staff(of: co).first { $0.id == personID }
        r.isManager = isManager
        r.name = n.name
        r.firstName = n.name.split(separator: " ").first.map(String.init) ?? n.name
        r.face = n.faceKey.map { MBArtKey.face($0) }
        let role = isManager ? "Manager" : (m.map { $0.role.prefix(1).uppercased() + $0.role.dropFirst() } ?? "")
        r.roleLine = role
        r.currencySymbolText = cur.country.currencySymbol
        r.symbol = cur.country.currencySymbol
        r.rate = cur.rate
        r.pay = isManager ? e.state.managerWage(ofBusiness: co.id) : (m?.monthlyWage ?? 0)
        r.payNow = cur.compact(r.pay)
        r.hoursNow = m?.weeklyHours ?? 0
        r.hoursLine = m?.weeklyHours.map { "\(Int(saturating: $0.rounded())) h a week" } ?? ""
        r.termsOpen = e.staffTermsUnlocked(companyID: companyID)
        let handler = e.contractHandler(companyID: companyID)
        r.hasHandler = handler != nil
        r.handlerLine = handler.flatMap { (h: ContractTalk.Handler) -> String? in
            isManager ? nil : "\(h.name) may settle up to \(cur.compact(h.payLimit)) a month (\(h.level >= 2 ? "full trust" : "within budget")); above that it comes to you."
        } ?? "Every change is agreed here."
        let talk = e.contractTalk(personID: personID)
        let asked = talk?.proposal.topic
        r.topics = e.contractTopics(companyID: companyID, personID: personID).filter { r.termsOpen || !ContractTalkInput.isExtra($0.topic) || $0.topic == asked }
        r.choices = e.contractChoices(companyID: companyID, personID: personID, topic: input.topic)
        let pv = e.contractPreview(companyID: companyID, personID: personID, proposal: input.proposal(r.choices))
        r.preview = PreviewRows(pv, cur)
        r.blocked = r.preview.blocked
        if let t = talk {
            var q = Request()
            q.topic = t.proposal.topic
            q.amount = t.proposal.amount
            q.offered = t.offered
            q.reason = t.reason
            q.delayUntil = t.delayUntil
            q.isRequest = t.isRequest
            q.isFinal = t.isFinal
            switch t.proposal.topic {
            case .payRise: q.figureText = "+\(Figures.percent(t.proposal.amount, decimals: 1)) on their pay"
            case .promotion: q.figureText = "\(cur.amount(t.proposal.amount)) a month for the new post"
            case .hours: q.figureText = "\(Int(saturating: t.proposal.amount.rounded())) hours a week"
            case .payBasis: q.figureText = "A fixed monthly salary"
            default: q.figureText = t.proposal.topic.title
            }
            r.request = q
            if t.isRequest {
                r.requestPreview = PreviewRows(e.contractPreview(companyID: companyID, personID: personID, proposal: t.proposal, asRequest: true), cur)
            }
            if [.payRise, .promotion, .hours].contains(t.proposal.topic), t.proposal.amount > 0 {
                let from = t.offered > 0 ? t.offered : (t.proposal.topic == .hours ? t.proposal.amount : 0)
                for share in [0.25, 0.5, 0.75] {
                    let v = from + (t.proposal.amount - from) * share
                    switch t.proposal.topic {
                    case .payRise:
                        let p = max(0.005, (v * 200).rounded() / 200)
                        r.partWay.append(p)
                        r.partWayTitles.append("+\(Figures.percent(p, decimals: 1))")
                    case .promotion:
                        let p = cur.roundedStep(v, about: 500)
                        r.partWay.append(p)
                        r.partWayTitles.append(cur.compact(p))
                    default:
                        let h = max(5, v.rounded())
                        r.partWay.append(h)
                        r.partWayTitles.append("\(Int(saturating: h)) h")
                    }
                }
            }
        }
        if let c = e.employmentContract(companyID: companyID, personID: personID) {
            r.workPercentNow = c.workingPercent
            var rows: [Row] = [
                Row(id: "type", label: "Type", value: c.typeLabel, sub: c.payBasisLabel),
                Row(id: "working", label: "Working", value: HireWords.percentText(c.workingPercent), sub: HireWords.hours(c.contractedHoursPerWeek)),
                Row(id: "started", label: "Started", value: GameCalendar.dateString(week: c.startWeek), sub: "")
            ]
            if let end = c.endWeek {
                rows.append(Row(id: "ends", label: "Ends", value: GameCalendar.dateString(week: end), sub: c.renewalQuestionWeek.map { "You are asked about renewing from " + GameCalendar.dateString(week: $0) } ?? ""))
            }
            if !c.seasonText.isEmpty { rows.append(Row(id: "season", label: "Season", value: c.seasonText, sub: "")) }
            rows.append(Row(id: "notice", label: "Notice", value: "\(HireWords.weeksText(c.resignationNoticeWeeks)) from them", sub: "From you: \(String(format: "%g", c.employerNoticeWeeks)) weeks without cause"))
            r.contract = rows
        }
        r.history = Array(e.contractHistory(companyID: companyID, personID: personID).reversed()).map { (h: ContractHistory.Entry) -> Row in
            Row(id: "\(h.id)", label: h.text, value: GameCalendar.dateString(week: h.week), sub: "")
        }
        let plans = e.contractChoices(companyID: companyID, personID: personID, topic: .bonus).filter { $0.id.hasPrefix("plan:") }
        let others = e.contractChoices(companyID: companyID, personID: personID, topic: .benefits).filter { c in
            (c.id.hasPrefix("perk:") && c.id.split(separator: ":").count == 2) || c.id.hasPrefix("exp:")
        }
        r.promiseBenefits = (plans + others).map { BenefitChoice(id: $0.id, title: $0.title) }
        return r
    }
}

extension MBTalkRouter {
    static func contractTalk(_ s: ContractTalkSummary, history: [HireLine]) -> MBTalk {
        let party = MBTalkParty(name: s.name, role: s.roleLine, face: s.face)
        let id = "contract.\(s.name)"
        var messages = contractOpening(s, id: id)
        for (i, l) in history.enumerated() {
            messages.append(MBChatMessage(id: "\(id).h\(i)", kind: l.mine ? .yours : .theirs, sender: l.mine ? nil : party, text: l.text, delivery: .sent))
        }
        if s.input.chosen || s.request?.isRequest == true || (s.request?.amount ?? 0) > 0 {
            messages += contractOffer(s, id: id + ".o", request: false)
        }
        return MBTalk(id: id, kind: .pay, party: party, title: "Pay and contract",
                      status: contractStatus(s), messages: messages, options: contractOptions(s))
    }

    static func contractStatus(_ s: ContractTalkSummary) -> MBTalkStatus {
        guard s.isEmployee else { return .closed }
        return s.request?.isRequest == true ? .needsAnswer : .waiting
    }

    static func contractOpening(_ s: ContractTalkSummary, id: String) -> [MBChatMessage] {
        let party = MBTalkParty(name: s.name, role: s.roleLine, face: s.face)
        var out: [MBChatMessage] = []
        let line: String
        if let q = s.request, q.isRequest {
            line = q.reason.isEmpty ? "A request about \(q.topic.title.lowercased())." : q.reason
        } else {
            line = "You wanted a word?"
        }
        out.append(MBChatMessage(id: id + ".t", kind: .theirs, sender: party, text: line))
        var figures = [MBChatFigure(label: "Pay now, a month", value: s.pay / (s.rate > 0 ? s.rate : 1), currency: s.currencySymbolText)]
        if s.hoursNow > 0 { figures.append(MBChatFigure(label: "Hours a week", value: s.hoursNow)) }
        out.append(MBChatMessage(id: id + ".f", kind: .figures, figures: figures))
        out.append(MBChatMessage(id: id + ".s", kind: .system, text: s.hoursLine.isEmpty ? s.handlerLine : s.hoursLine + " \u{00B7} " + s.handlerLine))
        if let q = s.request, q.isRequest {
            out.append(MBChatMessage(id: id + ".a", kind: .offer, offer: askOffer(s, q)))
        }
        return out
    }

    private static func askOffer(_ s: ContractTalkSummary, _ q: ContractTalkSummary.Request) -> MBChatOffer {
        let figure = contractFigure(s, request: true)
        return MBChatOffer(kindLine: "What \(s.firstName) asks for: \(q.topic.title)", amount: figure.amount, symbol: figure.symbol, unit: figure.unit)
    }

    static func contractFigure(_ s: ContractTalkSummary, request: Bool) -> (amount: Double, symbol: String, unit: String) {
        let i = s.input
        let rate = s.rate > 0 ? s.rate : 1
        let q = s.request
        let rows = request ? (s.requestPreview ?? s.preview) : s.preview
        switch request ? (q?.topic ?? i.topic) : i.topic {
        case .payRise:
            let p = request ? (q?.amount ?? 0) : i.percent
            return (s.pay * (1 + p) / rate, s.symbol, "a month")
        case .promotion:
            return ((request ? (q?.amount ?? 0) : i.pay) / rate, s.symbol, "a month")
        case .hours:
            if request { return (q?.amount ?? 0, "", "hours a week") }
            return i.choice == "percent" ? (i.workPercent, "", "percent of a full week") : (i.hours, "", "hours a week")
        default:
            return (abs(rows.costPerMonth) / rate, s.symbol, rows.costPerMonth < 0 ? "less a month" : "more a month")
        }
    }

    static func contractTrack(_ s: ContractTalkSummary) -> MBPayTrackModel? {
        let i = s.input
        let rate = s.rate > 0 ? s.rate : 1
        let q = s.request.flatMap { $0.isRequest || $0.amount > 0 ? $0 : nil }
        let match = q?.topic == i.topic ? q : nil
        func model(ask: Double?, offer: Double, low: Double, high: Double, mark: Double, label: String, currency: String, unit: String? = nil) -> MBPayTrackModel? {
            guard high > low else { return nil }
            let lo = min(low, offer, ask ?? offer), hi = max(high, offer, ask ?? offer)
            return MBPayTrackModel(theirAsk: ask, yourOffer: offer, range: lo...hi, marks: [MBPayTrackModel.Mark(label: label, value: mark)], currency: currency, gapUnit: unit)
        }
        switch i.topic {
        case .payRise:
            let base = s.pay / rate
            let ask: Double? = match.map { base * (1 + $0.amount) }
            return model(ask: ask, offer: base * (1 + i.percent), low: base * 1.005, high: base * 1.5, mark: base, label: "Pay now", currency: s.symbol)
        case .promotion:
            let offer = i.pay / rate
            let ask: Double? = match.map { $0.amount / rate }
            let anchor = ask ?? offer
            guard anchor > 0 else { return nil }
            return model(ask: ask, offer: offer, low: anchor * 0.5, high: anchor * 1.6, mark: s.pay / rate, label: "Pay now", currency: s.symbol)
        case .hours:
            if i.choice == "hours" {
                return model(ask: match?.amount, offer: i.hours, low: 5, high: 60, mark: s.hoursNow, label: "Now", currency: "", unit: "hours a week")
            }
            if i.choice == "percent" {
                return model(ask: match?.amount, offer: i.workPercent, low: 10, high: 100, mark: s.workPercentNow, label: "Now", currency: "", unit: "percent")
            }
            return nil
        default:
            return nil
        }
    }

    static func contractOffer(_ s: ContractTalkSummary, id: String, request: Bool) -> [MBChatMessage] {
        var out: [MBChatMessage] = []
        if let track = contractTrack(s) {
            out.append(MBChatMessage(id: id + ".k", kind: .payTrack, payTrack: track))
        }
        let rows = request ? (s.requestPreview ?? s.preview) : s.preview
        if rows.blocked.isEmpty {
            let figure = contractFigure(s, request: request)
            var details: [MBChatOffer.Detail] = []
            let now = s.payNow
            details.append(MBChatOffer.Detail(label: "Now", value: s.input.topic == .hours ? s.hoursLine : now + " a month"))
            details.append(MBChatOffer.Detail(label: "Cost", value: rows.monthText))
            details.append(MBChatOffer.Detail(label: "Over a year", value: rows.yearText))
            if rows.hoursBefore != rows.hoursAfter {
                details.append(MBChatOffer.Detail(label: "Hours a week", value: "\(String(format: "%g", rows.hoursBefore)) \u{2192} \(String(format: "%g", rows.hoursAfter))"))
            }
            out.append(MBChatMessage(id: id + ".c", kind: .offer,
                                     offer: MBChatOffer(kindLine: "Your proposal: \(s.input.topic.title)", amount: figure.amount, symbol: figure.symbol, unit: figure.unit, details: Array(details.prefix(4)))))
            var n = 0
            if rows.mayRefuse {
                out.append(MBChatMessage(id: id + ".n\(n)", kind: .system, text: "They may well say no to this. You find out when you put it to them."))
                n += 1
            }
            if let r = rows.reaction {
                out.append(MBChatMessage(id: id + ".n\(n)", kind: .system, text: "How they may react: \(s.firstName) is \(r)."))
                n += 1
            }
            for note in rows.notes {
                out.append(MBChatMessage(id: id + ".n\(n)", kind: .system, text: note))
                n += 1
            }
        } else {
            out.append(MBChatMessage(id: id + ".b", kind: .system, text: rows.blocked))
        }
        return out
    }

    static func contractSheet(_ s: ContractTalkSummary, id: String) -> MBChatMessage {
        var details: [MBChatOffer.Detail] = s.contract.prefix(3).map { MBChatOffer.Detail(label: $0.label, value: $0.value) }
        if s.contract.count > 3 { details.append(MBChatOffer.Detail(label: "", value: "and \(s.contract.count - 3) more")) }
        let past: [MBChatOffer.Detail] = s.history.prefix(3).map { MBChatOffer.Detail(label: $0.value, value: $0.label) }
        details += past
        if s.history.count > 3 { details.append(MBChatOffer.Detail(label: "", value: "and \(s.history.count - 3) more")) }
        return MBChatMessage(id: id, kind: .offer, offer: MBChatOffer(kindLine: "Your contract with \(s.firstName)", amount: s.pay / (s.rate > 0 ? s.rate : 1), symbol: s.symbol, unit: "a month", details: details))
    }

    static func contractOptions(_ s: ContractTalkSummary) -> [MBChatOption] {
        guard s.isEmployee else { return [] }
        let i = s.input
        var out: [MBChatOption] = []
        func add(_ id: String, _ title: String, _ consequence: String = "", _ role: MBChatOption.Role = .neutral, holds: Bool = false, blocked: String? = nil) {
            out.append(MBChatOption(id: id, title: title, consequence: consequence, role: role, holds: holds, blockedReason: blocked))
        }
        func marked(_ on: Bool, _ text: String) -> String { on ? "Selected" : text }
        func rateOptions(_ values: [Double]) {
            for v in values { add("rate:\(v)", "\(Figures.percent(v, decimals: 0))", marked(abs(i.rate - v) < 0.0001, "")) }
        }
        if let q = s.request, q.isRequest {
            add("agree", "Agree \u{00B7} \(q.figureText)", "", .positive, holds: true)
            let moved = i.topic == q.topic && s.partWay.indices.contains { k in abs(partValue(i, q.topic) - s.partWay[k]) < 0.0001 }
            for (k, v) in s.partWay.enumerated() {
                let share = [25, 50, 75][k]
                add("part:\(k)", "Meet them part way (\(Figures.percentPoints(Double(share), decimals: 0)))", marked(abs(partValue(i, q.topic) - v) < 0.0001 && i.topic == q.topic, s.partWayTitles[k]))
            }
            if moved { add("answer", "Answer with \(contractMoved(s))", "", .positive, holds: true) }
            if q.delayUntil == 0 { add("delay", "Delay \(ContractTalk.delayWeeks) weeks", "", .postpone) }
            let declineWords = s.requestPreview?.declineReaction.map { "They are \($0)." } ?? ""
            add("decline", "Decline", declineWords, .refusal, holds: true)
            if s.hasHandler { add("leave", "Leave it to the manager") }
            if s.termsOpen { add("promise", "Promise instead") }
            if !s.contract.isEmpty { add("contract", "Show the contract") }
            return out
        }
        if let q = s.request, q.amount > 0 {
            for (k, v) in s.partWay.enumerated() {
                let share = [25, 50, 75][k]
                add("part:\(k)", "Meet them part way (\(Figures.percentPoints(Double(share), decimals: 0)))", marked(abs(partValue(i, q.topic) - v) < 0.0001 && i.topic == q.topic, s.partWayTitles[k]))
            }
            add("drop", "Drop this talk")
            return out
        }
        if !i.chosen {
            for t in s.topics {
                add("topic:\(t.topic.rawValue)", t.topic.title, t.available ? "" : t.why, blocked: t.available ? nil : t.why)
            }
            if !s.contract.isEmpty { add("contract", "Show the contract") }
            return out
        }
        switch i.topic {
        case .payRise:
            for v in [0.03, 0.06, 0.10, 0.15] {
                add("pct:\(v)", "\(Figures.percentChange(v, decimals: 0))", marked(abs(i.percent - v) < 0.0001, ""))
            }
        case .promotion:
            for c in s.choices { add("choice:\(c.id)", c.title, marked(i.choice == c.id, c.detail)) }
            add("pay:-1", "Offer 5% less")
            add("pay:1", "Offer 5% more")
            for (n, label) in Authority.allCases.map({ (a: Authority) -> String in a.title }).enumerated() {
                add("auth:\(n)", label, marked(i.authority == n, "Authority"))
            }
        case .hours:
            for c in s.choices { add("choice:\(c.id)", c.title, marked(i.choice == c.id, c.detail)) }
            if i.choice == "percent" {
                for v in [20.0, 50.0, 80.0, 100.0] { add("wp:\(v)", "\(Figures.percentPoints(v, decimals: 0))", marked(abs(i.workPercent - v) < 0.0001, "")) }
            }
            if i.choice == "hours" {
                add("h:-5", "5 hours fewer")
                add("h:5", "5 hours more")
            }
        case .payBasis:
            for c in s.choices { add("choice:\(c.id)", c.title, marked(i.choice == c.id, c.detail)) }
            if i.choice == "mix" || i.choice == "com" { rateOptions(PayPlans.rateSteps) }
        case .bonus:
            if !s.isManager && !s.choices.isEmpty {
                for c in s.choices { add("choice:\(c.id)", c.title, marked(i.choice == c.id, c.detail)) }
                if i.choice == "commission" { rateOptions(PayPlans.rateSteps) }
            } else {
                rateOptions(s.isManager ? [0.05, 0.1, 0.15, 0.2, 0.3] : PayPlans.rateSteps)
            }
        case .term, .move:
            for c in s.choices { add("choice:\(c.id)", c.title, marked(i.choice == c.id, c.detail)) }
        case .benefits:
            for c in s.choices {
                let state = c.on.map { $0 ? "On now: confirming switches it off" : "Off now: confirming switches it on" } ?? c.detail
                add("choice:\(c.id)", c.title, marked(i.choice == c.id, state))
            }
        case .notice:
            for w in [0] + ContractTalk.noticeExtraChoices { add("weeks:\(w)", w == 0 ? "Law only" : "+\(w) weeks", marked(i.weeks == w, "")) }
        }
        add("put", "Put it to \(s.firstName)", "", .positive, holds: false, blocked: s.blocked.isEmpty ? nil : s.blocked)
        add("topics", "Another topic")
        if s.termsOpen { add("promise", "Promise instead") }
        if !s.contract.isEmpty { add("contract", "Show the contract") }
        return out
    }

    static func partValue(_ i: ContractTalkInput, _ t: ContractTalk.Topic) -> Double {
        switch t {
        case .payRise: return i.percent
        case .promotion: return i.pay
        default: return i.hours
        }
    }

    static func contractMoved(_ s: ContractTalkSummary) -> String {
        guard let q = s.request else { return "this" }
        let i = s.input
        switch q.topic {
        case .payRise: return "+\(Figures.percent(i.percent, decimals: 1))"
        case .promotion: return "\(s.symbol)\(Int((i.pay / (s.rate > 0 ? s.rate : 1)).rounded()).whole) a month"
        default: return "\(Int(saturating: i.hours.rounded())) hours a week"
        }
    }
}

struct ContractDiscussionHost: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    var companyID: Int
    var personID: Int
    var startTopic: ContractTalk.Topic? = nil

    @State private var input: ContractTalkInput?
    @State private var summary: ContractTalkSummary?
    @State private var lines: [HireLine] = []
    @State private var acts = 0
    @State private var promiseOpen = false

    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }

    var body: some View {
        Group {
            if let summary, summary.isEmployee {
                TalkScreen(talk: MBTalkRouter.contractTalk(summary, history: lines),
                           branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in answer(o) }, onBack: { dismiss() }))
                    .mbSheet(isPresented: $promiseOpen, title: "Promise", detent: .page) { promiseMaker(summary) }
            } else if summary != nil {
                ZStack {
                    MBGround().ignoresSafeArea()
                    Text("This person no longer works here.").mbText(.body, color: MB.inkSoft)
                }
            } else {
                MBGround().ignoresSafeArea()
            }
        }
        .task(id: input) { await build() }
    }

    private func build() async {
        guard let e = store.engine else { return }
        let current = input ?? ContractTalkInput.seed(e, companyID: companyID, personID: personID, startTopic: startTopic)
        if input == nil { input = current }
        if summary == nil { summary = ContractTalkSummary.make(e, companyID: companyID, personID: personID, input: current) }
    }

    private func promiseMaker(_ s: ContractTalkSummary) -> PromiseMaker {
        var words: [String: String] = [:]
        for k in StaffPromises.Kind.allCases { words[k.rawValue] = k.fulfilledBy }
        let benefits = s.promiseBenefits.map { PromiseMaker.Choice(id: $0.id, title: $0.title) }
        let requesting = s.request?.isRequest == true
        return PromiseMaker(kinds: StaffPromises.Kind.allCases, details: words, benefits: benefits, percents: [20, 50, 80, 100], current: s.input.workPercent, label: "Make a promise") { draft in
            promiseOpen = false
            let reply: ContractTalk.Reply? = requesting
                ? store.act { $0.contractRespond(companyID: companyID, personID: personID, decision: .promise(draft)) }
                : store.act { $0.promise(companyID: companyID, personID: personID, draft: draft) }
            if let reply, case .agreed(let t) = reply { store.show(t, tone: "good") }
            else if let reply, case .settled(let t) = reply { store.show(t, tone: "good") }
            else if let reply, case .notPossible(let t) = reply { store.show(t, tone: "warn") }
            dismiss()
        }
    }

    private func refresh(_ i: ContractTalkInput) -> ContractTalkSummary? {
        guard let e = store.engine else { return nil }
        let s = ContractTalkSummary.make(e, companyID: companyID, personID: personID, input: i)
        summary = s
        return s
    }

    private func answer(_ o: MBChatOption) -> MBTalkStep? {
        guard var i = input, let s = summary, let e = store.engine, let co = e.state.company(companyID) else { return nil }
        acts += 1
        i.acts = acts
        let base = "contract.\(personID).a\(acts)"
        let cur = e.currency(for: co)
        var lead: [MBChatMessage] = []
        var status = MBTalkStatus.waiting
        var ended = false
        func their(_ t: String) {
            lines.append(HireLine(mine: false, text: t))
            lead.append(MBChatMessage(id: base + ".t", kind: .theirs, sender: MBTalkParty(name: s.name, role: s.roleLine, face: s.face), text: t))
        }
        func sealed(_ request: Bool) {
            var card = MBTalkRouter.contractOffer(s, id: base + ".s", request: request).first { $0.kind == .offer }
            card?.offer?.decision = .signed
            if let card { lead.append(card) }
        }
        let parts = o.id.split(separator: ":", maxSplits: 1).map(String.init)
        let key = parts.first ?? ""
        let arg = parts.count > 1 ? parts[1] : ""
        var reply: ContractTalk.Reply?
        var sent = false
        switch key {
        case "agree":
            reply = store.act { $0.contractRespond(companyID: companyID, personID: personID, decision: .accept) }
            sent = true
            if let r = reply, case .agreed = r { sealed(true) }
        case "answer":
            let p = i.proposal(s.choices)
            reply = store.act { $0.contractRespond(companyID: companyID, personID: personID, decision: .counter(p.amount)) }
            sent = true
            if let r = reply, case .agreed = r { sealed(false) } else if let r = reply, case .settled = r { sealed(false) }
        case "delay":
            reply = store.act { $0.contractRespond(companyID: companyID, personID: personID, decision: .delay) }
            sent = true
        case "decline":
            reply = store.act { $0.contractRespond(companyID: companyID, personID: personID, decision: .decline) }
            sent = true
        case "leave":
            reply = store.act { $0.contractLeaveToManager(companyID: companyID, personID: personID) }
            sent = true
        case "put":
            let p = i.proposal(s.choices)
            let answering = s.request?.isRequest == true && s.request?.topic == i.topic
            reply = answering
                ? store.act { $0.contractRespond(companyID: companyID, personID: personID, decision: .counter(p.amount)) }
                : store.act { $0.contractPropose(companyID: companyID, personID: personID, proposal: p) }
            sent = true
            if let r = reply, case .agreed = r { sealed(false) } else if let r = reply, case .settled = r { sealed(false) }
        case "promise":
            promiseOpen = true
            lead.append(MBChatMessage(id: base + ".p", kind: .system, text: "Choose what to promise \(s.firstName)."))
        case "drop":
            _ = store.act { $0.contractWithdraw(personID: personID) }
            store.show("Talk dropped. Nothing changes for \(s.firstName).", tone: "n")
            i.chosen = false
        case "contract":
            lead.append(MBTalkRouter.contractSheet(s, id: base + ".c"))
        case "topics":
            i.chosen = false
        case "topic":
            if let t = ContractTalk.Topic(rawValue: arg) {
                i.retopic(t, e, companyID: companyID, personID: personID)
                i.chosen = true
            }
        case "part":
            if let k = Int(arg), s.partWay.indices.contains(k), let q = s.request {
                i.topic = q.topic
                switch q.topic {
                case .payRise: i.percent = s.partWay[k]
                case .promotion: i.pay = s.partWay[k]
                default: i.hours = s.partWay[k]; i.choice = "hours"
                }
                i.chosen = true
            }
        case "pct": i.percent = Double(arg) ?? i.percent
        case "choice":
            i.choice = arg
            if i.topic == .promotion, let ask = s.choices.first(where: { $0.id == arg })?.amount { i.pay = ask }
        case "pay": i.pay = cur.roundedStep(i.pay * (arg == "1" ? 1.05 : 0.95), about: 500)
        case "auth": i.authority = Int(arg) ?? i.authority
        case "wp": i.workPercent = Double(arg) ?? i.workPercent
        case "h": i.hours = min(60, max(5, i.hours + (Double(arg) ?? 0)))
        case "rate": i.rate = Double(arg) ?? i.rate
        case "weeks": i.weeks = Int(arg) ?? i.weeks
        default: break
        }
        if sent {
            guard let r = reply else {
                store.show("No game is loaded.", tone: "warn")
                return nil
            }
            switch r {
            case .agreed(let t), .settled(let t):
                their(t)
                store.show(t, tone: "good")
                status = .resolved
                ended = true
            case .counter(let amount, _, let t):
                their(t)
                switch i.topic {
                case .payRise: i.percent = amount
                case .promotion: i.pay = amount
                case .hours: i.hours = amount
                default: break
                }
            case .delayed(_, let t):
                their(t)
                store.show(t, tone: "n")
            case .declined(let t), .unwilling(let t):
                their(t)
                lead.append(MBChatMessage(id: base + ".d", kind: .system, text: "They did not accept"))
            case .resigned(let t):
                their(t)
                lead.append(MBChatMessage(id: base + ".r", kind: .system, text: "\(s.firstName) has resigned"))
                status = .closed
                ended = true
                TeamWallMemory.shared.expectLeave(companyID: companyID, ids: [personID])
                MBHaptics.play(.personLeave)
                MBSound.play(.personLeave)
            case .notPossible(let t):
                their(t)
                store.show(t, tone: "warn")
            }
        }
        input = i
        guard let next = refresh(i) else { return nil }
        if ended { return MBTalkStep(messages: lead, options: [], status: status) }
        status = MBTalkRouter.contractStatus(next)
        let follow = MBTalkRouter.contractOffer(next, id: base + ".o", request: false)
        let tail = next.request?.isRequest == true || next.input.chosen ? follow : []
        return MBTalkStep(messages: lead + (key == "contract" || key == "promise" ? [] : tail), options: MBTalkRouter.contractOptions(next), status: status)
    }
}
