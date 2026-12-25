import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Investments
import Events

public struct ChannelStopQuestion: Equatable, Sendable {
    public var title: String
    public var message: String
}

public struct AddOnChoice: Equatable, Sendable, Identifiable {
    public var id: String { knobID + "." + String(option) }
    public var knobID: String
    public var option: Int
    public var name: String
    public var isOn: Bool
    public var licences: [String]
    public var fees: Double
    public var monthly: Double
    public var effects: [String]
    public var blocked: String?
}

public extension GameEngine {
    enum ActionResult: Equatable { case done, refused(String) }

    mutating func markOwnerAction(_ companyID: Int) {
        guard state.company(companyID) != nil else { return }
        update { s, _, _ in OwnerAttention.stamp(&s, companyID: companyID) }
    }

    mutating func notePayoff(_ kind: PayoffChoice, companyID: Int, wage: Double = 0, cost: Double = 0, days: Int = 0) {
        update { s, _, _ in DayPayoff.record(&s, kind, companyID: companyID, wage: wage, cost: cost, days: days) }
    }

    mutating func startCompany(tradeID: String, cityID: String, size: Double? = nil, name: String? = nil, countryCode: String? = nil,
                               quickSetup: Bool = true, allowRetired: Bool = false) -> Result<Int, CompanySetup.StartError> {
        var result: Result<Int, CompanySetup.StartError> = .failure(.notAllowedHere)
        guard let trade = data.catalog[tradeID],
              SpecialFamilies.isStartable(trade) || (allowRetired && SpecialFamilies.isRetired(trade) && CompanyWeek.isSupported(trade)) else { return .failure(.notYetAvailable) }
        update { s, data, ctx in
            result = CompanySetup.create(&s, tradeID: tradeID, cityID: cityID, size: size, name: name, countryCode: countryCode, data: data, context: ctx)
            if case .success(let id) = result {
                s.stockGovernmentMachineShopForPlayer(data: data)
                if quickSetup && Tutorial.isComplete(s) { _ = CompanySetup.quickSetup(&s, companyID: id, data: data) }
                s.note("You started \(s.company(id)?.name ?? "a company").", tone: "good", companyID: id)
                DayMoves.openCard(&s, data: data)
            }
        }
        return result
    }

    @discardableResult
    mutating func setAllPrices(companyID: Int, multiplier: Double) -> SettingResult {
        defer { markOwnerAction(companyID) }
        return applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, d, _ in
            SalesItems.setAllPrices(&s, companyID: companyID, multiplier: multiplier, data: d)
            if let i = s.companyIndex(companyID) { s.companies[i].set("chose", 1) }
        }
    }

    @discardableResult
    mutating func setOwnerHours(companyID: Int, hours: Double) -> SettingResult {
        defer { markOwnerAction(companyID) }
        return applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            let others = CapacityModel.ownerHoursCommitted(s, except: companyID)
            s.companies[i].ownerHours = max(0, min(hours, 80 - others))
        }
    }

    @discardableResult
    mutating func setWorksHere(companyID: Int, works: Bool) -> SettingResult {
        applySetting(refuse: { $0.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            if works {
                s.companies[i].raw["ownOut"] = nil
                let room = max(0, OwnerHours.weeklyCap - CapacityModel.ownerHoursCommitted(s, except: companyID))
                s.companies[i].ownerHours = min(40, room)
            } else {
                s.companies[i].set("ownOut", true)
                s.companies[i].ownerHours = 0
            }
        }
    }


    @discardableResult
    mutating func toggleKnobOption(companyID: Int, knob: String, option: Int, on: Bool) -> ActionResult {
        var result = ActionResult.done
        update { s, data, _ in
            guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type],
                  let k = bd.knobs.first(where: { $0.id == knob }), k.isMulti, k.options.indices.contains(option) else { result = .refused("not a choice of this business"); return }
            let now = KnobChange.currentValue(s.companies[i], k)
            let mask = Knobs.mask(now, option: option, on: on)
            if mask == now { return }
            if case .refused(let why) = KnobChange.apply(&s, data, companyID: companyID, knob: knob, value: mask) { result = .refused(why) }
        }
        return result
    }

    func knobChangeQuote(companyID: Int, knob: String, option: Int) -> KnobChangeQuote? {
        KnobChange.quote(state, data, companyID: companyID, knob: knob, value: option)
    }

    func knobToggleQuote(companyID: Int, knob: String, option: Int, on: Bool) -> KnobChangeQuote? {
        guard let co = state.company(companyID), let k = data.catalog[co.type]?.knobs.first(where: { $0.id == knob }), k.isMulti else { return nil }
        return KnobChange.quote(state, data, companyID: companyID, knob: knob, value: Knobs.mask(KnobChange.currentValue(co, k), option: option, on: on))
    }

    func addOnChoices(companyID: Int) -> [AddOnChoice] {
        guard let co = state.company(companyID), co.status.isLive, let bd = data.catalog[co.type] else { return [] }
        return bd.knobs.filter(\.isMulti).flatMap { k -> [AddOnChoice] in
            let mask = KnobChange.currentValue(co, k)
            return k.options.indices.map { i -> AddOnChoice in
                let on = mask & (1 << i) != 0
                let quote = knobToggleQuote(companyID: companyID, knob: k.id, option: i, on: !on)
                return AddOnChoice(knobID: k.id, option: i, name: k.options[i].name, isOn: on, licences: on ? [] : quote?.documents.map(\.name) ?? [],
                                   fees: on ? 0 : quote?.totalCost ?? 0, monthly: quote?.monthlyRunningCost ?? 0, effects: quote?.onPaper ?? [], blocked: quote?.blocked)
            }
        }
    }

    func knobChangePreview(companyID: Int, knob: String, option: Int) -> KnobPreview? {
        KnobChange.preview(state, data, companyID: companyID, knob: knob, value: option)
    }

    func knobGovernedBy(companyID: Int, knob: String) -> String? { state.company(companyID).flatMap { KnobChange.governedBy(state, $0, knob: knob) } }

    @discardableResult
    mutating func changeKnob(companyID: Int, knob: String, option: Int) -> KnobChangeOutcome {
        var out = KnobChangeOutcome.refused("not a choice of this business")
        update { s, data, _ in
            guard let co = s.company(companyID), let k = data.catalog[co.type]?.knobs.first(where: { $0.id == knob }), !k.isMulti else { return }
            out = KnobChange.apply(&s, data, companyID: companyID, knob: knob, value: option)
            OwnerAttention.stamp(&s, companyID: companyID)
        }
        return out
    }

    mutating func setCampaign(companyID: Int, channel: String, weeklyBudget: Double, weeks: Int? = nil) -> ActionResult {
        defer { markOwnerAction(companyID) }
        var result = ActionResult.done
        let channels = marketing.channels
        update { s, data, _ in
            guard let i = s.companyIndex(companyID), let c = channels[channel] else { result = .refused("unknown channel"); return }
            if c.offered(in: World(state: s, data: data).country(s.companies[i])) == nil { result = .refused("not available in this country"); return }
            if let only = c.onlyInCountry, only != s.companies[i].countryCode { result = .refused("not available in this country"); return }
            if weeklyBudget > 0, let why = FranchiseStandards.campaignRefusal(s.companies[i], channel: channel) { result = .refused(why); return }
            var mkt = s.companies[i].value(CompanyKey.marketing)
            var mktEnd = s.companies[i].value("mktEnd")
            let cur = mkt[channel]
            if let w = weeks, w > 0, weeklyBudget > 0 {
                if w < c.minimumWeeks { result = .refused("this channel needs at least \(c.minimumWeeks) weeks"); return }
                if !cur.isNull, !cur["lock"].isNull, Double(s.week + w) < cur["lock"].double { result = .refused("locked for \(Int(cur["lock"].double) - s.week) more weeks"); return }
            }
            if weeklyBudget <= 0 {
                if !cur.isNull, !cur["lock"].isNull, Double(s.week) < cur["lock"].double { result = .refused("locked for \(Int(cur["lock"].double) - s.week) more weeks"); return }
                mkt = Marketing.removing(mkt, channel)
                mktEnd = Marketing.removing(mktEnd, channel)
            } else if !cur.isNull {
                if weeklyBudget < cur["b"].double, !cur["lock"].isNull, Double(s.week) < cur["lock"].double { result = .refused("locked for \(Int(cur["lock"].double) - s.week) more weeks"); return }
                mkt[channel]["b"] = .number(weeklyBudget)
            } else {
                mkt[channel] = .object(["b": .number(weeklyBudget), "since": .number(Double(s.week)), "lock": .number(Double(s.week + c.minimumWeeks))])
                mktEnd = Marketing.removing(mktEnd, channel)
            }
            if weeklyBudget > 0, let w = weeks {
                if w > 0 { mktEnd[channel] = .number(Double(s.week + w)) } else { mktEnd = Marketing.removing(mktEnd, channel) }
            }
            s.companies[i].set(CompanyKey.marketing, mkt)
            s.companies[i].set("mktEnd", mktEnd)
        }
        return result
    }

    func channelStopQuestion(companyID: Int, channel: String) -> ChannelStopQuestion? {
        guard let co = state.company(companyID), let c = marketing.channels[channel] else { return nil }
        let running = co.value(CompanyKey.marketing)[channel]
        guard !running.isNull, running["lock"].isNull || Double(state.week) >= running["lock"].double else { return nil }
        let lost = c.isSlow ? "It has been building up, and started again it begins from nothing." : "Fewer new people will hear about you."
        return ChannelStopQuestion(title: "Stop \(c.name)?", message: "It ends today and nothing more is spent. " + lost)
    }

    func marketingChannels(companyID: Int) -> [MarketingChannel] {
        guard let co = state.company(companyID) else { return [] }
        let country = World(state: state, data: data).country(co)
        return marketing.channels.values.compactMap { $0.offered(in: country) }
            .filter { $0.onlyInCountry == nil || $0.onlyInCountry == co.countryCode }
            .sorted { $0.isPrimeTime != $1.isPrimeTime ? !$0.isPrimeTime : $0.name < $1.name }
    }

    func campaignPlan(companyID: Int, channel: String, weeklyBudget: Double, weeks: Int?) -> CampaignPlan? {
        guard let co = state.company(companyID), let c = marketing.channels[channel] else { return nil }
        let cur = co.value(CompanyKey.marketing)[channel]
        let left = cur.isNull || cur["lock"].isNull ? 0 : max(0, Int(cur["lock"].double) - state.week)
        let w = (weeks ?? 0) > 0 ? weeks : nil
        let util = co.lastWeek.utilization
        return CampaignPlan(lockedWeeks: cur.isNull ? c.minimumWeeks : left, weeks: w, totalCost: w.map { weeklyBudget * Double($0) },
                            nearCapacity: util > 0.9,
                            blocked: FranchiseStandards.campaignRefusal(co, channel: channel))
    }

    mutating func searchWorkers(companyID: Int, role: String, mode: Hiring.SearchMode) -> [Person] {
        var out: [Person] = []
        update { s, data, _ in
            guard let co = s.company(companyID) else { return }
            let fee = Hiring.searchFee(mode)
            if fee > 0 { Payments.companyPays(&s, companyID: companyID, amount: fee, category: "oth", label: "Search for staff") }
            out = Hiring.search(role: role, company: co, mode: mode, state: &s, data: data)
        }
        return out
    }

    mutating func takeLoan(kind: String, amount: Double, termMonths: Int, security: AssetRef? = nil) -> Banking.LoanOfferResult {
        var out = Banking.LoanOfferResult.declined
        update { s, data, ctx in
            let nw = Valuation.netWorth(s, trades: data.catalog).total
            let collateral = Luxury.collateral(s)
            switch Banking.take(kind: kind, amount: amount, termMonths: termMonths, security: security, state: &s, netWorth: nw, collateral: collateral, context: ctx) {
            case .ok: out = .ok
            case .declined: out = .declined
            case .tooSmall: out = .tooSmall
            }
        }
        return out
    }

    func loanOffer(kind: String, amount: Double, security: AssetRef? = nil) -> LoanOffer {
        Banking.offer(kind: kind, amount: amount, state: state, netWorth: netWorth.total, collateral: Luxury.collateral(state), security: security, context: context)
    }

    mutating func repayLoan(id: Int, amount: Double) -> Bool {
        var ok = false
        update { s, _, ctx in ok = Banking.repay(loanID: id, amount: amount, state: &s, context: ctx) }
        return ok
    }

    mutating func buyInvestment(_ kind: Brokerage.Kind, symbol: String, amount: Double) -> Brokerage.BuyResult {
        var r = Brokerage.BuyResult.notEnoughCash
        update { s, _, ctx in r = Brokerage.buy(&s, kind, symbol, amount: amount, currency: ctx.homeCurrency(s)) }
        return r
    }
    mutating func sellInvestment(_ kind: Brokerage.Kind, symbol: String, fraction: Double) {
        update { s, _, ctx in
            Brokerage.sell(&s, kind, symbol, fraction: fraction, currency: ctx.homeCurrency(s))
            PersonalFinance.withholdNow(&s, context: ctx)
        }
    }
    mutating func openDeposit(amount: Double, weeks: Int) -> Bool {
        var ok = false
        update { s, _, _ in ok = Brokerage.openDeposit(&s, amount: amount, weeks: weeks) }
        return ok
    }
}

public extension Banking {
    enum LoanOfferResult: Equatable { case ok, declined, tooSmall }
}

public extension GameEngine {
    func openingChecklist(companyID: Int) -> [OpeningChecklist.Item] {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return [] }
        return OpeningChecklist.items(co, bd, World(state: state, data: data))
    }

    @discardableResult
    mutating func quickSetupWithinBudget(companyID: Int) -> CompanySetup.SetupReport {
        var rep = CompanySetup.SetupReport()
        guard !tutorialHoldsSetup else { return rep }
        update { s, d, _ in rep = CompanySetup.quickSetupReport(&s, companyID: companyID, data: d, options: .careful) }
        return rep
    }
    mutating func quickSetup(companyID: Int) -> [String] {
        var bought: [String] = []
        guard !tutorialHoldsSetup else { return bought }
        update { s, data, _ in bought = CompanySetup.quickSetup(&s, companyID: companyID, data: data) }
        return bought
    }

    @discardableResult
    mutating func orderOpeningStock(companyID: Int) -> Bool {
        var done = false
        update { s, data, _ in if let i = s.companyIndex(companyID) { done = OpeningChecklist.orderStock(&s, companyIndex: i, data: data) } }
        return done
    }

    @discardableResult
    mutating func openCompany(companyID: Int) -> OpeningChecklist.OpenResult {
        var r = OpeningChecklist.OpenResult.missing
        update { s, data, _ in if let i = s.companyIndex(companyID) { r = OpeningChecklist.open(&s, companyIndex: i, data: data) } }
        return r
    }

    func hireableRoles(companyID: Int) -> [String] {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return [] }
        var roles = bd.standardStaff.map { $0.role }
        if MarketMap.market(of: co, state, data: data) != nil, !roles.contains("mktan") { roles.append("mktan") }
        return roles
    }

    func tradeInfo(companyID: Int) -> Trade? { state.company(companyID).flatMap { data.catalog[$0.type] } }
}
