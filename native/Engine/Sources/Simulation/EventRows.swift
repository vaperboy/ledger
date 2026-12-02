import Foundation
import GameCore

public enum EventRow: String, CaseIterable, Sendable {
    case decisionCompany, decisionPack, decisionFiller, decisionStrategic, decisionMisconduct, decisionFollowUp, decisionAnswered, decisionExpired, managerHandled
    case daySales, bigPayment, goodAutoEvent, dividendIn, quarterlyResults, companySold, startupExit, fundClosed, deferredSaleMoney, prizeClaimed
    case badAutoEvent, taxAudit, inspectionFine, deliveryTrouble, stockLoss, supplierChange, supplierEnded, payrollShort
    case loanTrouble, loanOnTrack, lendersWantCash, overdraftExceeded, aboutToBeSold, companyBankrupt, creditRatingCut, yearEndTax, accountFrozen, gameOver
    case workerQuit, poachAttempt, managerResigns, appointed, serviceStory, retirement, strike, partnerJoins, partnerLeaves
    case offerReceived, buyerWalked, bigMeetingOffer, stakeBought, contractOffer, contractSigned, contractRenewed, contractPenalty, contractLost, tenderWon, tenderLost, listed
    case breakdown, ransomware, fire, healthScare, dataLeak, premisesDamage
    case lawsuit, courtWon, courtLost, suedByParty, investigation, scandal, rulesFavour, competitionAuthority, antitrust, licenceReview, dirtyTrick, tradeAssociation
    case rivalOpens, rivalPriceCut, rivalBust, rivalGroupMove, outvotedSold, marketEvent, marketCrashWarning
    case stormComing, stormDamage, weatherForecast, bigWeatherWarning, countryEvent, inflation, macroShock
    case trophy, netWorthThreshold, profitStreak, levelUp, featureUnlocked, companyFeatureUnlocked, newRank, careerGoal, ladderGoal, ambition, richList, richListTopTen, businessAwards, top50, firstYear, weeklyRecord, annualReport, startupFounded
    case emergencyBoard, meetingItem, meetingResult, shareholderQuestion
    case cashLow, firstSale, firstCompanyFounded, laterCompanyFounded, hireSigned, loanApproved, luxuryAcquired, purchasePaid, orderFilled, seasonClaimed, boxOpened, actionRefused, saveError
    case playerNotice, returnRecap, lockedNotice, otherNews, silent, alsoToday, moreUpdates

    public var isAppSourced: Bool {
        switch self {
        case .daySales, .bigPayment, .decisionAnswered, .prizeClaimed, .gameOver, .contractSigned, .featureUnlocked, .companyFeatureUnlocked, .weeklyRecord, .bigWeatherWarning,
             .cashLow, .firstSale, .firstCompanyFounded, .laterCompanyFounded, .hireSigned, .loanApproved, .luxuryAcquired, .purchasePaid, .orderFilled, .seasonClaimed, .boxOpened, .actionRefused, .saveError,
             .playerNotice, .returnRecap, .lockedNotice, .alsoToday, .moreUpdates:
            return true
        default:
            return false
        }
    }
}

public struct EventFacts: Equatable, Sendable {
    public enum Source: Sendable { case message, report, note }
    public var source: Source
    public var from: String
    public var title: String
    public var body: String
    public var kind: String
    public var tone: String
    public var status: String
    public var hasOptions: Bool
    public var ev: String
    public var did: String
    public var sev: Int
    public var companyID: Int
    public var filler: Bool
    public var pack: Bool

    public init(source: Source, from: String, title: String, body: String, kind: String, tone: String, status: String, hasOptions: Bool, ev: String, did: String, sev: Int, companyID: Int, filler: Bool, pack: Bool) {
        self.source = source; self.from = from; self.title = title; self.body = body; self.kind = kind; self.tone = tone; self.status = status
        self.hasOptions = hasOptions; self.ev = ev; self.did = did; self.sev = sev; self.companyID = companyID; self.filler = filler; self.pack = pack
    }

    public init(message m: Message) {
        self.init(source: .message, from: m.from, title: m.title, body: m.body, kind: m.kind, tone: m.tone, status: m.status, hasOptions: !m.options.isEmpty,
                  ev: m.str("ev"), did: m.value("data")["id"].string, sev: m.int("sev"), companyID: m.companyID, filler: m.flag("filler"), pack: m.int("pk") == 1)
    }

    public init(journal j: JournalEntry) {
        let src: Source = j.kind == .note ? .note : (j.route == .report ? .report : .message)
        self.init(source: src, from: j.from, title: j.title, body: j.body, kind: "info", tone: j.tone, status: "done", hasOptions: false,
                  ev: "", did: "", sev: 0, companyID: j.companyID, filler: false, pack: false)
    }
}

public enum EventRows {
    public static func row(_ f: EventFacts, state s: GameState) -> EventRow {
        let company = s.company(f.companyID)
        let name = company?.name ?? ""
        let t = f.title
        let fr = f.from
        let open = f.status == "open"
        if f.source == .note { return noteRow(f, t: t, company: company != nil, name: name) }

        if f.hasOptions && !open { return .managerHandled }
        if fr == "Creditors" && t.hasSuffix(" is about to be sold") { return .aboutToBeSold }
        if (t.hasSuffix(" has gone bankrupt") && fr != "Market") || (fr == "Bank" && t.hasSuffix(" was sold by creditors")) { return .companyBankrupt }
        if fr == "Market" && (t.hasSuffix(" has gone bankrupt") || t.hasSuffix(" has run out of money")) { return .rivalBust }
        if fr == "Bank" && (t == "Overdraft limit exceeded" || t == "Final warning: forced sale in 3 weeks") { return .overdraftExceeded }
        if fr == "Bank" && (t.hasPrefix("Missed loan payment at ") || t.hasPrefix("Loan covenant breached at ") || t.hasPrefix("Bank calls the loan at ")) { return .loanTrouble }
        if fr == "Bank" && t.hasPrefix("Loan back on track at ") { return .loanOnTrack }
        if fr == "Your lenders" { return .lendersWantCash }
        if fr == "Tax office" && (t == "Your year-end tax settlement may be more than your cash" || t.hasPrefix("Tax bill of ")) { return .yearEndTax }
        if fr == "Your bank" && t.hasPrefix("Account frozen at ") { return .accountFrozen }
        if t.hasPrefix("Payroll short at ") { return .payrollShort }
        if t == "Your credit rating has been cut" { return .creditRatingCut }
        if fr == "Your broker" { return .marketCrashWarning }
        if t.hasPrefix("Investigation at ") { return .investigation }
        if fr == "News" && t.hasPrefix("Scandal: ") { return .scandal }
        if t.hasPrefix("Customer data has leaked from ") || (fr == "News" && t.hasSuffix(" hid a data leak")) { return .dataLeak }
        if f.ev == "p_ransomware" || t.hasPrefix("Ransomware has locked the systems at ") { return .ransomware }
        if f.ev == "p_fire_small" { return .fire }
        if f.ev == "p_covid_style" { return .healthScare }
        if ["w_cold_pipes", "w_rain_leak", "s_cold_chain"].contains(f.ev) { return .premisesDamage }
        if ["g_break", "l_break", "pr_machine", "aft_relapse"].contains(f.ev) { return .breakdown }
        if ["Competition authority", "Consumer authority"].contains(fr) && !f.hasOptions { return .competitionAuthority }
        if f.did == "t_antitrust" { return .antitrust }
        if ["r_licence_review", "chainlicwarn", "chainlicreview"].contains(f.ev) { return .licenceReview }
        if fr == "Authorities" && (t == "Dirty trick traced" || t.hasPrefix("Audit at ")) { return .dirtyTrick }
        if (fr == "District court" && t.hasPrefix("You lost against ")) || t.hasPrefix("Lost by default: ") || ((t.hasPrefix("Court ruling: ") || t.hasPrefix("Lawsuit: ")) && f.tone == "bad") { return .courtLost }
        if (fr == "District court" && t.hasPrefix("You won against ")) || t.hasPrefix("Court ruling: ") || t.hasPrefix("Lawsuit: ") { return .courtWon }
        if t.hasPrefix("A customer is suing ") && f.hasOptions { return .lawsuit }
        if f.did == "x_claim" { return .suedByParty }
        if t.hasPrefix("The rules shift a little in ") { return .rulesFavour }
        if (t.hasPrefix("Warning from ") || t.hasPrefix("Fine from ") || t.hasPrefix("Removed from ")) && t.hasSuffix(fr) { return .tradeAssociation }
        if t.hasPrefix("Audit finished for ") { return .taxAudit }
        if t.hasPrefix("Inspection at ") || (fr == "Lawyer for the staff" && t.hasPrefix("Wage claim against ")) { return .inspectionFine }
        if fr == "Your insurer" && (["Fire in the stock room", "Water damage to stock", "Stock stolen"].contains(t) || t.hasSuffix(" was stolen") || t.hasPrefix("Damage to ")) { return .stockLoss }
        if fr == "Weather service" && f.hasOptions { return .stormComing }
        if fr == "Weather service" || fr == "Tourism board" { return .weatherForecast }
        if fr == "Economy" && t == "Prices are rising faster than expected" { return .inflation }
        if ["m_recession", "m_energy_crisis", "m_trade_war", "m_stock_crash", "m_housing_slump"].contains(f.ev) { return .macroShock }
        if fr == "Economy" || f.did.hasPrefix("c_") || f.ev.hasPrefix("m_") { return .countryEvent }
        if fr.hasPrefix("Shareholders of ") && (t.hasPrefix("Outvoted: ") || t.hasSuffix(" is sold")) { return .outvotedSold }
        if fr == "Emergency board meeting" || (fr.hasSuffix(" board") && f.sev >= 3 && f.tone == "bad") { return .emergencyBoard }
        if fr.hasSuffix(" board") && t.contains(" put an item to the weekly meeting: ") { return .meetingItem }
        if fr.hasSuffix(" board") && !f.hasOptions { return .meetingResult }
        if fr.hasPrefix("Shareholders of ") || fr.hasSuffix(", shareholder") { return .shareholderQuestion }
        if fr.hasSuffix(" partners") && t.contains(" joined ") { return .partnerJoins }
        if fr.hasSuffix(" partners") && (t.contains(" sold you their shares") || t.hasSuffix(" wants to sell")) { return .partnerLeaves }
        if fr == "Stock exchange" && t.hasSuffix(" is now listed") { return .listed }
        if fr == "Stock exchange" && t.hasPrefix("Quarterly results: ") { return .quarterlyResults }
        if t.hasPrefix("Award: ") { return .tenderWon }
        if t.hasPrefix("Not awarded: ") { return .tenderLost }
        if t.hasPrefix("Renewed: ") || t.hasPrefix("Extended: ") { return .contractRenewed }
        if t.hasPrefix("Penalty: ") { return .contractPenalty }
        if t.hasPrefix("Contract cancelled: ") || t.hasPrefix("Contract ended: ") || (t.hasSuffix(" has gone under") && f.companyID != 0) { return .contractLost }
        if t.hasPrefix("Offer for ") { return .offerReceived }
        if t.hasPrefix("Big meeting: ") { return .bigMeetingOffer }
        if t == "You bought a rival" { return .stakeBought }
        if t == "The deal did not go through" || t == "Not enough cash for the purchase" { return .buyerWalked }
        if t == "The fund has closed" { return .fundClosed }
        if ["t_poached", "aft_headhunt"].contains(f.ev) || t.hasPrefix("A rival wants to hire ") || t.hasSuffix(" wants to hire your manager") { return .poachAttempt }
        if t.contains(" opens next to ") || t == "A cheap rival enters your market" { return .rivalOpens }
        if (fr == "Market" && t.contains(" cut prices ")) || t == "A rival is cutting its prices" || ["d_price_war", "chainpwreply", "chainpwlong", "chainpwtruce", "aft_pwreply"].contains(f.ev) { return .rivalPriceCut }
        if (fr == "Market" && t.contains(" bought your supplier ")) || (f.hasOptions && t.contains(" wants to buy ") && fr.contains(", ")) || t.hasPrefix("Final offer for ") || t == "A rival is struggling" || t.hasSuffix(" is selling, cheaply") || t.contains(" now owns a stake in ") { return .rivalGroupMove }
        if fr == "Market" { return .marketEvent }
        if fr == "News" && t == "You are on the rich list" { return .richList }
        if fr == "News" && t.hasPrefix("Top ten in ") { return .richListTopTen }
        if fr == "Business awards" && f.tone == "good" { return .businessAwards }
        if t.hasPrefix("The Top 50 of ") { return .top50 }
        if fr == "Your accountant" && t.hasSuffix(" has finished its first year") { return .firstYear }
        if fr == "Annual report" { return .annualReport }
        if fr == "Ambition" && t.hasSuffix(" complete") { return .silent }
        if t.contains(" has resigned from ") || t.contains(" resigns from ") { return .managerResigns }
        if !f.hasOptions && (t.contains(" appointed as ") || (company != nil && t.hasSuffix(" takes over " + name))) { return .appointed }
        if t.hasSuffix(" is retiring") { return .retirement }
        if !f.hasOptions && f.companyID != 0 && (t.contains(" years at ") || t.contains(" years running ")) { return .serviceStory }
        if ["Supplier ended the supply", "Supply ended", "Your supplier will stop supplying"].contains(t) || t.hasPrefix("Supplier gone: ") || t.hasPrefix("Suppliers stop delivering to ") || t.hasSuffix(" ended your supply deal") { return .supplierEnded }
        if t.hasSuffix(" raised its prices") || t.hasSuffix(" ran out of capacity") || t == "A delivery arrived short" || t == "Your supplier has gone quiet" || t.contains(" could not deliver to ") { return .supplierChange }
        if fr == "Deliveries" { return .deliveryTrouble }
        if f.hasOptions && open {
            if f.filler { return .decisionFiller }
            if ["m_tax", "m_quality", "m_bank", "m_bribe"].contains(f.did) { return .decisionMisconduct }
            if f.ev.hasPrefix("aft_") { return .decisionFollowUp }
            if !f.did.isEmpty { return .decisionStrategic }
            if f.pack { return .decisionPack }
            return .decisionCompany
        }
        if company != nil && fr == name && !f.hasOptions && f.tone == "good" { return .goodAutoEvent }
        if company != nil && fr == name && !f.hasOptions && f.tone == "bad" { return .badAutoEvent }
        return .otherNews
    }

    private static func noteRow(_ f: EventFacts, t: String, company: Bool, name: String) -> EventRow {
        if t.hasPrefix("Staff at ") && t.hasSuffix(" went on strike for two weeks.") { return .strike }
        if f.tone == "bad" && t.contains(" damaged ") && t.contains(": about ") { return .stormDamage }
        if t.hasPrefix("No answer in time on \"") { return .decisionExpired }
        if f.tone == "bad" && company && t.hasSuffix(" left " + name + ".") { return .workerQuit }
        if f.tone == "good" && t.hasPrefix("Sold ") && t.contains(" for ") && t.contains(" to ") { return .companySold }
        if t.hasPrefix("The money still owed for ") { return .deferredSaleMoney }
        if t.hasPrefix("Exit: ") { return .startupExit }
        if t.hasSuffix(" is founded as a company of yours.") || t.hasSuffix(" is launched.") { return .startupFounded }
        if f.companyID == 0 && (t.hasPrefix("You bought ") || t.hasPrefix("You now own ")) { return .stakeBought }
        if t.hasSuffix(" walked away.") || t.hasSuffix(" walked away from the deal.") || t.hasPrefix("Another bidder won the stake in ") || t.hasPrefix("You could not raise ") { return .buyerWalked }
        if t.contains(" paid a dividend of ") { return .dividendIn }
        if t.hasSuffix(" won the case.") { return .courtWon }
        if t.hasPrefix("The other owners of ") { return .shareholderQuestion }
        return .silent
    }

    public static func row(celebration c: Celebration) -> EventRow {
        if c.kind == "trophy" { return .trophy }
        if c.art == "milestone.networth" { return .netWorthThreshold }
        if c.art == "milestone.streak" { return .profitStreak }
        if c.title.hasPrefix("Level ") { return .levelUp }
        if c.title.hasPrefix("New rank: ") { return .newRank }
        if c.kind == "goal" && c.art == "goal.career" { return .careerGoal }
        if c.kind == "goal" { return .ladderGoal }
        return .ambition
    }

    public static func expiredTitle(_ note: String) -> String? {
        let prefix = "No answer in time on \""
        guard note.hasPrefix(prefix) else { return nil }
        let rest = note.dropFirst(prefix.count)
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[rest.startIndex..<end])
    }
}
