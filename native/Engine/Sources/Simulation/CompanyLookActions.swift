import Foundation
import GameCore
import Businesses

public struct LogoChoice: Identifiable, Equatable, Sendable {
    public var logo: LogoCatalogue.Logo
    public var unlocked: Bool
    public var how: String
    public var id: String { logo.id }
}

public enum SignStyle: String, CaseIterable, Sendable {
    case board, painted, neon
}

public enum SignLettering: String, CaseIterable, Sendable {
    case clean, classic, hand
}

public struct CompanyTradeStanding: Equatable, Sendable {
    public var rank: Int
    public var total: Int
    public var trade: String
    public var city: String

    public init(rank: Int, total: Int, trade: String, city: String) {
        self.rank = rank
        self.total = total
        self.trade = trade
        self.city = city
    }

    public var line: String { ProjectTenders.ordinal(rank) + " " + trade.lowercased() + " in " + city }
}

public extension GameEngine {
    func companyTradeStanding(companyID: Int) -> CompanyTradeStanding? {
        guard let co = state.company(companyID), co.status == .open else { return nil }
        let others: [Competitors.Member] = Competitors.members(state, for: co)
        guard let marketStart = others.map(\.sinceWeek).min() else { return nil }
        let opened: (Company) -> Int = { (c: Company) -> Int in c.openedWeek ?? c.foundedWeek }
        let mine: [Company] = state.companies.filter { (c: Company) -> Bool in c.status == .open && c.type == co.type && c.cityID == co.cityID }
        let threshold: Int = max(opened(co), marketStart)
        let othersBefore: Int = others.filter { (m: Competitors.Member) -> Bool in m.sinceWeek <= threshold }.count
        let mineBefore: Int = mine.filter { (c: Company) -> Bool in (opened(c), c.id) < (opened(co), co.id) }.count
        return CompanyTradeStanding(rank: 1 + othersBefore + mineBefore, total: others.count + mine.count, trade: tradeName(co), city: cityName(co))
    }

    func ownedLogos() -> Set<String> { Set((state.rest["logos"] ?? .null).array.map { (v: JSONValue) -> String in v.string }) }

    func logoChoices(perks: Set<String> = []) -> [LogoChoice] {
        let level: Int = PlayerLevel.info(state).level
        let ladder: Bool = Gates.ladderOn(state)
        let owned: Set<String> = ownedLogos()
        return LogoCatalogue.all.map { (l: LogoCatalogue.Logo) -> LogoChoice in
            LogoChoice(logo: l, unlocked: LogoCatalogue.isUnlocked(l, level: level, ladderOn: ladder, owned: owned, perks: perks), how: LogoCatalogue.how(l))
        }
    }

    func companyLogoID(companyID: Int) -> String { state.company(companyID)?.value("logo").string ?? "" }

    @discardableResult
    mutating func setCompanyLogo(companyID: Int, logoID: String, perks: Set<String> = []) -> SettingResult {
        let choices: [LogoChoice] = logoChoices(perks: perks)
        return applySetting(refuse: { s in
            guard s.company(companyID) != nil else { return "That company no longer exists." }
            guard let c = choices.first(where: { (x: LogoChoice) -> Bool in x.id == logoID }) else { return "That logo does not exist." }
            return c.unlocked ? nil : "Not unlocked yet: " + c.how.lowercased() + "."
        }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            for j in s.companies.indices where j != i && s.companies[j].value("logo").string == logoID { s.companies[j].set("logo", "") }
            s.companies[i].set("logo", logoID)
        }
    }

    func companyUsingLogo(_ logoID: String, besides companyID: Int) -> Company? {
        state.companies.first { (c: Company) -> Bool in c.id != companyID && c.status.isLive && c.value("logo").string == logoID }
    }

    @discardableResult
    mutating func clearCompanyLogo(companyID: Int) -> SettingResult {
        applySetting(refuse: { (s: GameState) -> String? in s.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            s.companies[i].set("logo", "")
        }
    }

    func companyStyle(companyID: Int) -> (theme: String, badge: String) {
        let c: Company? = state.company(companyID)
        return (c?.value("hue").string ?? "", c?.value("mark").string ?? "")
    }

    @discardableResult
    mutating func setCompanyStyle(companyID: Int, theme: String? = nil, badge: String? = nil) -> SettingResult {
        applySetting(refuse: { (s: GameState) -> String? in s.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            if let theme { s.companies[i].set("hue", theme) }
            if let badge { s.companies[i].set("mark", badge) }
        }
    }

    func companySign(companyID: Int) -> (style: SignStyle, lettering: SignLettering) {
        let c: Company? = state.company(companyID)
        return (SignStyle(rawValue: c?.value("sign").string ?? "") ?? .board, SignLettering(rawValue: c?.value("lettering").string ?? "") ?? .clean)
    }

    @discardableResult
    mutating func setCompanySign(companyID: Int, style: SignStyle? = nil, lettering: SignLettering? = nil) -> SettingResult {
        applySetting(refuse: { (s: GameState) -> String? in s.company(companyID) == nil ? "That company no longer exists." : nil }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            if let style { s.companies[i].set("sign", style.rawValue) }
            if let lettering { s.companies[i].set("lettering", lettering.rawValue) }
        }
    }

    func companyBackdrop(companyID: Int) -> String { state.company(companyID)?.value("backdrop").string ?? "" }

    @discardableResult
    mutating func setCompanyBackdrop(companyID: Int, id: String) -> SettingResult {
        applySetting(refuse: { (s: GameState) -> String? in
            if s.company(companyID) == nil { return "That company no longer exists." }
            if let r = SeasonRewards.item(id), r.kind == .backdrop, !r.fitsCompany { return "That backdrop is for your player card." }
            return nil
        }, probe: { $0.companySnapshot(companyID) }) { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            s.companies[i].set("backdrop", id)
        }
    }

    mutating func grantLogo(_ id: String) {
        guard LogoCatalogue.logo(id) != nil, !ownedLogos().contains(id) else { return }
        update { s, _, _ in
            var list: [JSONValue] = (s.rest["logos"] ?? .null).array
            list.append(.string(id))
            s.rest["logos"] = .array(list)
        }
    }
}
