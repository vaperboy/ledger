import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {
    public struct EmergencyKind: Sendable { public var title: String; public var options: [(String, String)] }
    public static let emergencyKinds: [String: EmergencyKind] = [
        "drop": EmergencyKind(title: "Revenue fell sharply", options: [("Cut prices one step", "price-"), ("Marketing push, +50%", "mkt+"), ("Wait and watch", "wait")]),
        "cash": EmergencyKind(title: "Cash is running out", options: [("Stop all marketing", "mkt0"), ("Wait and watch", "wait")]),
        "mgr": EmergencyKind(title: "The manager has left", options: [("Find a new manager now", "hire"), ("Run it yourself, 20 h", "self"), ("Wait and watch", "wait")]),
        "loss": EmergencyKind(title: "Three months of losses", options: [("Put it up for sale", "sell"), ("Cut costs: stop marketing", "mkt0"), ("Give it three more months", "wait")]),
        "stock": EmergencyKind(title: "Selling out again and again", options: [("Ask suppliers for generous orders", "stock"), ("Give stock to the assistant", "asst"), ("Wait and watch", "wait")]),
        "rating": EmergencyKind(title: "Reviews are falling fast", options: [("Train the staff", "course"), ("Raise pay 5%", "raise"), ("Wait and watch", "wait")]),
    ]

    static let emergencyOutcomes: [String: String] = [
        "price-": "Prices cut one step from tomorrow.",
        "mkt+": "Marketing raised by half from tomorrow.",
        "mkt0": "All marketing stopped from tomorrow.",
        "hire": "A new manager is being sought.",
        "self": "You run it yourself, 20 hours a week.",
        "sell": "The company is listed for sale.",
        "stock": "Suppliers are asked for generous orders from now on.",
        "asst": "Stock is now the assistant's job.",
        "course": "Staff training booked.",
        "raise": "Staff pay raised by 5%.",
        "wait": "Nothing changed. The company is being watched.",
    ]

    public static func emergencyOutcome(_ s: GameState, message m: Message, option idx: Int) -> String? {
        let kind = m.value("data")["kind"].string
        guard let E = emergencyKinds[kind], E.options.indices.contains(idx) else { return nil }
        return emergencyOutcomes[E.options[idx].1]
    }

    @discardableResult
    static func doEmergency(_ s: inout GameState, companyID: Int, code: String, data: GameData) -> String {
        guard let i = s.companyIndex(companyID) else { return "" }
        let co = s.companies[i]
        let chain = Chains.chain(s, of: co)
        let cur = World(state: s, data: data).currency(co)
        switch code {
        case "price-":
            if chain != nil { Chains.setStoreRule(&s, companyID: companyID, rule: .priceSteps(max(-1, co.value(CompanyKey.storeRules)["price"].double - 1))) } else { s.companies[i].priceLevel = max(-3, co.priceLevel - 1) }
        case "mkt+":
            var m = co.value(CompanyKey.marketing)
            for (k, v) in m.object { m[k]["b"] = .number(jsRound(v["b"].double * 1.5)) }
            s.companies[i].set(CompanyKey.marketing, m)
        case "mkt0": s.companies[i].set(CompanyKey.marketing, .object([:]))
        case "hire": return "hire"
        case "self": s.companies[i].ownerHours = max(co.ownerHours, 20)
        case "sell": listForSale(&s, companyID: companyID)
        case "stock":
            PlayerSupply.setGenerosity(&s, buyer: companyID, line: SupplyMap.stockLine(co.type)?.line ?? "", .generous)
        case "asst":
            var a = co.value(CompanyKey.assistant)
            if a["npc"].int != 0 { var d = a["duties"].array.map { $0.string }; if !d.contains("equip") { d = Array(d.suffix(1)) + ["equip"] }; a["duties"] = .array(d.map { .string($0) }); s.companies[i].set(CompanyKey.assistant, a) }
        case "course":
            Payments.companyPays(&s, companyID: companyID, amount: cur.scaledPrice(4000) * Double(max(1, s.staff(of: co).count)), category: "oth", label: "Staff training")
            s.companies[i].quality = min(100, s.companies[i].quality + 4)
        case "raise":
            var staff = s[staffAt: i]
            for k in staff.indices { staff[k].monthlyWage = cur.roundedStep(staff[k].monthlyWage * 1.05, about: 100); staff[k].happyUntilWeek = s.week + 26 }
            s[staffAt: i] = staff
        default: break
        }
        return ""
    }

    static func emergency(_ s: inout GameState, companyID: Int, kind: String, why: String, data: GameData) {
        guard let ci = s.companyIndex(companyID), let E = emergencyKinds[kind] else { return }
        let co = s.companies[ci]
        var emg = co.value("emg12")
        if !emg[kind].isNull && Double(s.week) - emg[kind].double < 6 { return }
        let mg = co.managerID.flatMap { s.people[$0] }
        if mg == nil && kind != "mgr" { return }
        emg[kind] = .number(Double(s.week)); s.companies[ci].set("emg12", emg)
        s.addMessage(kind: "ask", from: mg?.name ?? co.name, title: "\(E.title) at \(co.name)", body: why + (mg != nil ? "\nWhat do you want me to do?" : ""), companyID: companyID, tone: "bad", status: "open",
                     options: E.options.map { .option($0.0) }, action: "emg37", data: .object(["kind": .string(kind)]), expiresWeek: s.week + 2)
    }

    public static func handlesAnswer(_ action: String) -> Bool { ["emg37", "cpx56", "mprop"].contains(action) }
    public static func answerGroup(_ s: inout GameState, message m: Message, option idx: Int, data: GameData, context fc: FinanceContext, marketing: MarketingTables) {
        let d = m.value("data")
        switch m.actionID {
        case "emg37":
            if let E = emergencyKinds[d["kind"].string], E.options.indices.contains(idx) { doEmergency(&s, companyID: m.companyID, code: E.options[idx].1, data: data) }
        case "mprop": answerProposal(&s, message: m, option: idx, data: data, marketing: marketing)
        case "cpx56": if idx == 0, s.company(d["co"].int) != nil { Chains.setStoreRule(&s, companyID: d["co"].int, rule: .priceSteps(d["v"].double)) }
        default: break
        }
    }

    static func watchWeekly(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices {
            let co0 = s.companies[i]
            guard co0.status == .open, co0.hasLastWeek else { continue }
            var rw = co0.value("rw12").array.map { $0.double }
            rw.append(jsRound(co0.lastWeek.revenue)); rw = Array(rw.suffix(10))
            s.companies[i].set("rw12", .array(rw.map { .number($0) }))
            let wkD = s.cash - (co0.value("cashPrev").isNull ? s.cash : co0.num("cashPrev"))
            s.companies[i].set("wkD", wkD); s.companies[i].set("cashPrev", s.cash)
            let co = s.companies[i]
            let cur = World(state: s, data: data).currency(co)
            let age = s.week - (co.openedWeek ?? co.foundedWeek)
            if rw.count >= 6 && age >= 8 {
                let avg = rw[(rw.count - 6)..<(rw.count - 2)].reduce(0, +) / 4, last2 = Array(rw.suffix(2))
                if avg > cur.scaledPrice(2000) && last2.allSatisfy({ $0 < avg * 0.75 }) {
                    emergency(&s, companyID: co.id, kind: "drop", why: "Revenue the last two weeks: \(cur.display(last2[0])) and \(cur.display(last2[1])), against about \(cur.display(jsRound(avg))) a week before.", data: data)
                }
            }
            if wkD < 0 && s.cash > 0 && s.cash / -wkD < 4 {
                emergency(&s, companyID: co.id, kind: "cash", why: "Cash \(cur.display(jsRound(s.cash))), and the company burns about \(cur.display(jsRound(-wkD))) a week. That is under four weeks left.", data: data)
            }
            if !co.value("mgr12").isNull && co.managerID == nil && !s.staff(of: co).isEmpty {
                emergency(&s, companyID: co.id, kind: "mgr", why: "\(s.people[co.value("mgr12").int]?.name ?? "The manager") is gone. \(s.staff(of: co).count) staff have no one in charge.", data: data)
            }
            s.companies[i].set("mgr12", co.managerID.map { .number(Double($0)) } ?? .null)
            if GameCalendar.isMonthEnd(week: s.week) {
                let H = Array(co.activityHistory.suffix(3))
                if age >= 26 && H.count == 3 && H.allSatisfy({ $0.profit < 0 }) {
                    emergency(&s, companyID: co.id, kind: "loss", why: "Losses: \(H.map { cur.display(jsRound($0.profit)) }.joined(separator: ", ")).", data: data)
                }
            }
            let so = co.value("dlast")["so"].double
            let so12 = so >= 3 ? co.int("so12") + 1 : 0
            s.companies[i].set("so12", so12)
            if so12 >= 2 { emergency(&s, companyID: co.id, kind: "stock", why: "Sold out \(Int(so)) days last week, about \(co.value("dlast")["lost"].int) sales lost.", data: data) }
            let r = Pricing.rating(co)
            let rth = Array((co.value("rth12").array.map { $0.double } + [r]).suffix(5))
            s.companies[i].set("rth12", .array(rth.map { .number($0) }))
            if rth.count >= 5 && rth[0] - r >= 0.4 && co.int(CompanyKey.reviewCount) >= 20 {
                emergency(&s, companyID: co.id, kind: "rating", why: "The rating fell from \(NumberStyle.home.number(rth[0], decimals: 1)) to \(NumberStyle.home.number(r, decimals: 1)) in a month.", data: data)
            }
        }
        sweepBoards(&s)
        briefing(&s, data: data)
    }

    static func briefing(_ s: inout GameState, data: GameData) {
        guard let lh = Headquarters.rightHand(s), lh.briefing != "off", let n = s.people[lh.personID] else { return }
        if lh.briefing == "month" && !GameCalendar.isMonthEnd(week: s.week) { return }
        let open = s.inbox.filter { $0.status == "open" }.count
        let live = s.companies.filter { $0.status == .open }
        let losers = live.filter { $0.num("wkD") < 0 }.prefix(3).map { $0.name }
        let so = live.filter { $0.value("dlast")["so"].double > 0 }.prefix(2).map { $0.name }
        let cur = playerCurrency(s, data)
        let lines = [open > 0 ? "\(open) thing\(open > 1 ? "s" : "") wait\(open > 1 ? "" : "s") for you." : "Nothing waits for you.",
                     losers.isEmpty ? "Every company made money last week." : "Losing money last week: \(losers.joined(separator: ", ")).",
                     so.isEmpty ? "" : "Sold out: \(so.joined(separator: ", ")).", "Your cash: \(cur.display(jsRound(s.cash)))."].filter { !$0.isEmpty }
        s.addMessage(kind: "info", from: n.name, title: "\(lh.briefing == "week" ? "Weekly" : "Monthly") briefing", body: lines.joined(separator: "\n"), tone: "n", status: "done")
    }

    public struct AnalystLine: Equatable, Sendable { public var companyID: Int; public var name: String; public var lines: [String]; public var history: [Double] }

    @discardableResult
    public static func analystReport(_ s: inout GameState, companyID: Int?, data: GameData) -> [AnalystLine]? {
        guard Headquarters.has(s, "ana") else { return nil }
        let cos = s.companies.filter { $0.status == .open && (companyID == nil || $0.id == companyID) }
        guard !cos.isEmpty else { return nil }
        var out: [AnalystLine] = []
        for co in cos {
            let h = co.value("trf").array.map { $0.double }
            var l: [String] = []
            if h.count >= 6 {
                let a = h.suffix(4).reduce(0, +) / 4, rest = Array(h.suffix(8).prefix(max(0, min(4, h.count - 4))))
                let b = rest.isEmpty ? 0 : rest.reduce(0, +) / Double(rest.count)
                if b > 0 { l.append("Sales over the last four weeks are \(a >= b ? "up" : "down") \(Int(saturating: jsRound(abs(a / b - 1) * 100)))% on the four before.") }
            }
            if let u = co.lastWeek.reportedUtilization {
                l.append(u > 0.95 ? "We are at the limit of what we can deliver and turn people away." : u < 0.5 ? "We use less than half our capacity." : "We use about \(Int(saturating: jsRound(u * 100)))% of our capacity.")
            }
            if let bd = data.catalog[co.type] {
                let c = CapacityModel.compute(co, bd, World(state: s, data: data))
                if let bot = c.bottleneck { l.append("The weakest link is \(bot.label).") }
            }
            if h.count >= 4, let last = h.last, last > 0 {
                let e = h.suffix(4).reduce(0, +) / 4
                l.append("In two months I expect weekly sales \(e >= last ? "around \(Int(saturating: jsRound((e / last - 1) * 100)))% higher" : "around \(Int(saturating: jsRound((1 - e / last) * 100)))% lower").")
            }
            out.append(AnalystLine(companyID: co.id, name: co.name, lines: l, history: h))
        }
        var reports = s.rest["areports"]?.array ?? []
        reports.insert(.object(["w": .number(Double(s.week)), "who": companyID.map { .number(Double($0)) } ?? "all", "items": .array(out.map { .object(["co": .number(Double($0.companyID)), "name": .string($0.name), "lines": .array($0.lines.map { .string($0) })]) })]), at: 0)
        s.rest["areports"] = .array(Array(reports.prefix(6)))
        s.addMessage(kind: "info", from: Headquarters.staff(s).first { $0["role"].string == "ana" }?["name"].string ?? "Data analyst", title: companyID == nil ? "Report: all companies" : "Report: \(cos[0].name)",
                     body: out.map { "\($0.name): \($0.lines.joined(separator: " "))" }.joined(separator: "\n"), tone: "n", status: "done")
        return out
    }

    public static func attentionDrift(_ co: Company, week: Int) -> Double {
        guard co.managerID != nil, co.status == .open else { return 0 }
        let lastMeeting = co.value(CompanyKey.lastMeetingWeek).isNull ? -1e9 : co.num(CompanyKey.lastMeetingWeek)
        let started = co.value(CompanyKey.managerStartWeek).isNull ? Double(co.openedWeek ?? 0) : co.num(CompanyKey.managerStartWeek)
        let w = Double(week) - max(lastMeeting, started) - 8
        return w <= 0 ? 0 : min(0.12, w * 0.005)
    }
    public static func weeksSinceMeeting(_ co: Company, week: Int) -> Int {
        let lastMeeting = co.value(CompanyKey.lastMeetingWeek).isNull ? -1e9 : co.num(CompanyKey.lastMeetingWeek)
        let started = co.value(CompanyKey.managerStartWeek).isNull ? Double(co.openedWeek ?? 0) : co.num(CompanyKey.managerStartWeek)
        return week - Int(max(lastMeeting, started))
    }
    public static func managersDueMeeting(_ s: GameState) -> [Company] { s.companies.filter { attentionDrift($0, week: s.week) > 0 || ($0.managerID != nil && $0.status == .open && weeksSinceMeeting($0, week: s.week) >= 8) } }
}
