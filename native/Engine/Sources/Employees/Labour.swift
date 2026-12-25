import Foundation
import GameCore
import Countries

public struct LabourRules: Equatable, Sendable {
    public struct Band: Equatable, Sendable { public var from: Double; public var value: Double }

    public var minMonthly = 0.0
    public var statutory = false
    public var stdHours = 40.0
    public var overtimePremium = 0.0
    public var noticeWeeks = 0.0
    public var noticePerYear = 0.0
    public var noticeMax = 0.0
    public var severancePerYear = 0.0
    public var severanceMin = 0.0
    public var severanceMax = 0.0
    public var severanceAfterYears = 0.0
    public var leaveDays = 0.0
    public var leaveCalendarDays = false
    public var leaveWeeks: Double { leaveDays / (leaveCalendarDays ? 7 : 5) }
    public var probationWeeks = 0.0
    public var probationNoticeWeeks = 0.0
    public var atWill = false
    public var noticeBands: [Band] = []
    public var severanceTiers: [Band] = []
    public var severanceBaseWeeks = 0.0
    public var severancePremiumPerYear = 0.0
    public var severanceMaxYears = 0.0
    public var severanceReasons: Set<String> = [TerminationReason.redundancy.rawValue, TerminationReason.unjustified.rawValue]
    public var noticeReasons: Set<String> = [TerminationReason.redundancy.rawValue, TerminationReason.unjustified.rawValue]
    public var fundRate = 0.0
    public var fundFineRate = 0.0
    public var fundFineReasons: Set<String> = [TerminationReason.redundancy.rawValue, TerminationReason.unjustified.rawValue]
    public var massLayoffNoticeWeeks = 0.0
    public var fixedTermNoticeWeeks = 0.0
    public var fixedTermMaxWeeks = 0.0
    public var fixedTermMaxRenewals = 0.0

    public var sickWaitingDays = 0.0
    public var sickEmployerShare = 1.0
    public var sickEmployerDays = 260.0
    public var sickWeeklyCap = 0.0
    public var sickStateShare = 0.0

    public init() {}

    public init(code: String) {
        let j = CountryTraits.labour(code)
        guard !j.isNull else { return }
        func n(_ k: String, _ d: Double = 0) -> Double { j[k].isNull ? d : j[k].double }
        minMonthly = n("minMonthly"); statutory = j["statutory"].bool; stdHours = max(1, n("stdHours", 40)); overtimePremium = n("overtimePremium")
        noticeWeeks = n("noticeWeeks"); noticePerYear = n("noticePerYear"); noticeMax = n("noticeMax")
        severancePerYear = n("severancePerYear"); severanceMin = n("severanceMin"); severanceMax = n("severanceMax"); severanceAfterYears = n("severanceAfterYears")
        leaveDays = n("leaveDays"); leaveCalendarDays = j["leaveUnit"].string == "calendar"; probationWeeks = n("probationWeeks"); probationNoticeWeeks = n("probationNoticeWeeks"); atWill = j["atWill"].bool
        noticeBands = j["noticeBands"].array.map { Band(from: $0[0].double, value: $0[1].double) }.sorted { $0.from < $1.from }
        severanceTiers = j["severanceTiersMonths"].array.map { Band(from: $0[0].double, value: $0[1].double * 52 / 12) }.sorted { $0.from < $1.from }
        severanceBaseWeeks = n("severanceBaseWeeks"); severancePremiumPerYear = n("severancePremiumPerYear"); severanceMaxYears = n("severanceMaxYears")
        if !j["severanceReasons"].isNull { severanceReasons = Set(j["severanceReasons"].array.map { $0.string }) }
        if !j["noticeReasons"].isNull { noticeReasons = Set(j["noticeReasons"].array.map { $0.string }) }
        fundRate = n("fundRate"); fundFineRate = n("fundFineRate")
        if !j["fundFineReasons"].isNull { fundFineReasons = Set(j["fundFineReasons"].array.map { $0.string }) }
        massLayoffNoticeWeeks = n("massLayoffNoticeWeeks")
        fixedTermNoticeWeeks = n("fixedTermNoticeWeeks")
        fixedTermMaxWeeks = n("fixedTermMaxWeeks"); fixedTermMaxRenewals = n("fixedTermMaxRenewals")
        let sick = j["sick"]
        if !sick.isNull {
            sickWaitingDays = sick["waitingDays"].double; sickEmployerShare = sick["employerShare"].double; sickEmployerDays = sick["employerDays"].double
            sickWeeklyCap = sick["weeklyCap"].double; sickStateShare = sick["stateShare"].double
        }
    }

    public func employerSickPay(weeklyWage: Double, days: Double = 5, rate: Double = 1, capScale: Double = 1) -> Double {
        let paidDays = max(0, min(days - sickWaitingDays, sickEmployerDays))
        guard paidDays > 0 else { return 0 }
        var perWeek = weeklyWage * sickEmployerShare
        if sickWeeklyCap > 0 { perWeek = min(perWeek, sickWeeklyCap * rate * capScale) }
        return perWeek * paidDays / 5
    }

    public init(country: Country) { self.init(code: country.code) }

    public var hasMinimum: Bool { minMonthly > 0 }

    public func minimumMonthly(hours: Double, rate: Double, inflationIndex: Double) -> Double {
        guard hasMinimum else { return 0 }
        return minMonthly * rate * inflationIndex * max(0, hours) / stdHours
    }

    public func overtimeThreshold(contracted: Double) -> Double { max(stdHours, min(contracted, StaffModel.fullWeekHours)) }

    public func overtimeHours(worked: Double, contracted: Double) -> Double { max(0, worked - overtimeThreshold(contracted: contracted)) }

    public func overtimePay(monthlyWage: Double, contracted: Double, worked: Double) -> Double {
        let h = max(1, contracted)
        return monthlyWage * 12 / 52 / h * overtimeHours(worked: worked, contracted: contracted) * (1 + overtimePremium)
    }

    public func tirednessThreshold(contracted: Double) -> Double { min(40, overtimeThreshold(contracted: contracted)) }

    public enum TerminationReason: String, Sendable { case redundancy, unjustified, forCause, resignation
        case expiry }

    public struct Termination: Equatable, Sendable {
        public var noticeWeeks: Double
        public var severanceWeeks: Double
        public var fundFineMonths = 0.0
        public var weeks: Double { noticeWeeks + severanceWeeks }

        public init(noticeWeeks: Double, severanceWeeks: Double, fundFineMonths: Double = 0) {
            self.noticeWeeks = noticeWeeks; self.severanceWeeks = severanceWeeks; self.fundFineMonths = fundFineMonths
        }

        public func payments(monthlyWage: Double, employerSocial: Double) -> (notice: Double, severance: Double, fine: Double) {
            (monthlyWage * 12 / 52 * noticeWeeks * (1 + employerSocial), monthlyWage * 12 / 52 * severanceWeeks, monthlyWage * fundFineMonths)
        }

        public func cost(monthlyWage: Double, employerSocial: Double) -> Double {
            let p = payments(monthlyWage: monthlyWage, employerSocial: employerSocial)
            return p.notice + p.severance + p.fine
        }
    }

    public func termination(tenureWeeks: Double, withCause: Bool = false, onNotice: Bool = false, reason: TerminationReason? = nil,
                            massLayoff: Bool = false) -> Termination {
        let why = reason ?? (withCause ? .forCause : .redundancy)
        if onNotice { return Termination(noticeWeeks: 0, severanceWeeks: 0) }
        let years = max(0, tenureWeeks) / 52
        let inProbation = tenureWeeks < probationWeeks
        var notice = 0.0
        if noticeReasons.contains(why.rawValue) {
            if !noticeBands.isEmpty {
                notice = noticeBands.last { years >= $0.from }?.value ?? 0
            } else if inProbation {
                notice = probationNoticeWeeks
            } else {
                notice = noticeWeeks + noticePerYear * years.rounded(.down)
            }
            if noticeMax > 0 { notice = min(notice, noticeMax) }
            if massLayoff { notice = max(notice, massLayoffNoticeWeeks) }
        }
        var sev = 0.0
        let hasSeverance = severancePerYear > 0 || severanceMin > 0 || !severanceTiers.isEmpty || severanceBaseWeeks > 0 || severancePremiumPerYear > 0
        if hasSeverance && !inProbation && severanceReasons.contains(why.rawValue) && years >= severanceAfterYears {
            let y = severanceMaxYears > 0 ? min(years, severanceMaxYears) : years
            var part = 0.0
            if !severanceTiers.isEmpty {
                for (i, t) in severanceTiers.enumerated() {
                    let upper = i + 1 < severanceTiers.count ? severanceTiers[i + 1].from : Double.infinity
                    part += max(0, min(y, upper) - t.from) * t.value
                }
            } else {
                part = severancePerYear * y
            }
            sev = max(severanceMin, severanceBaseWeeks + part + severancePremiumPerYear * y)
            if severanceMax > 0 { sev = min(sev, severanceMax) }
        }
        var fine = 0.0
        if fundFineRate > 0 && fundRate > 0 && fundFineReasons.contains(why.rawValue) { fine = fundFineRate * fundRate * max(0, tenureWeeks) * 12 / 52 }
        return Termination(noticeWeeks: notice, severanceWeeks: sev, fundFineMonths: fine)
    }

    public func canClaimUnfairDismissal(tenureWeeks: Double) -> Bool { !atWill && tenureWeeks >= probationWeeks }

    public struct Plain: Equatable, Sendable {
        public var value: String
        public var detail: String

        public init(value: String, detail: String) {
            self.value = value
            self.detail = detail
        }
    }

    public func fullWeekMinimum(rate: Double, inflationIndex: Double) -> Double {
        minimumMonthly(hours: stdHours, rate: rate, inflationIndex: inflationIndex)
    }

    public static func number(_ x: Double) -> String { x == x.rounded() ? "\(Int(x))" : NumberStyle.home.number(x, decimals: 1) }

    public static func span(_ weeks: Double) -> String {
        if weeks == 0.5 { return "half a week" }
        let months = (weeks * 3 / 13).rounded()
        if months >= 1 && abs(weeks - months * 13 / 3) < 0.1 { return months == 1 ? "1 month" : "\(Int(months)) months" }
        return weeks == 1 ? "1 week" : "\(number(weeks)) weeks"
    }

    private static func sentences(_ parts: [String]) -> String {
        parts.count == 1 ? parts[0] : parts.map { $0 + "." }.joined(separator: " ")
    }

    public func extraHours() -> Plain {
        Plain(value: overtimePremium > 0 ? "\(Figures.percentChange(overtimePremium, decimals: 0)) pay" : "Same pay", detail: "They make people tired")
    }

    public func lettingGo(currency: Currency) -> Plain {
        let zero = currency.amount(0)
        if atWill { return Plain(value: zero, detail: "You or the worker can stop on any day") }
        if let first = noticeBands.first(where: { $0.value > 0 }), let last = noticeBands.last {
            let range = first.value == last.value ? Self.span(first.value) : "\(Self.number(first.value)) to \(Self.number(last.value)) weeks"
            return Plain(value: range, detail: "You pay \(range) more, by how long they worked here")
        }
        guard noticeWeeks > 0 || noticePerYear > 0 else { return Plain(value: zero, detail: "Nothing extra to pay") }
        var main = noticeWeeks > 0 ? "You pay \(Self.span(noticeWeeks).replacingOccurrences(of: "1 month", with: "1 more month"))" : "You pay"
        if noticeWeeks > 0 && !main.contains("more month") { main += " more" }
        if noticePerYear > 0 {
            main += (noticeWeeks > 0 ? " and " : " ") + "\(Self.span(noticePerYear)) for each year"
            if noticeMax > 0 { main += ", \(Self.number(noticeMax)) weeks at most" }
        }
        var parts = [main]
        if probationWeeks > 0 { parts.append(probationNoticeWeeks > 0 ? "In trial time only \(Self.span(probationNoticeWeeks))" : "In trial time nothing") }
        return Plain(value: Self.span(noticeWeeks > 0 ? noticeWeeks : noticePerYear), detail: Self.sentences(parts))
    }

    public func goodbyeMoney() -> Plain {
        if !severanceTiers.isEmpty || severanceBaseWeeks > 0 || severancePremiumPerYear > 0 {
            return Plain(value: "By years", detail: "More for each year, if it was not their fault")
        }
        if severancePerYear > 0 {
            return Plain(value: "\(Self.span(severancePerYear)) a year",
                         detail: severanceAfterYears > 0 ? "After \(Self.number(severanceAfterYears)) years, if it was not their fault" : "If it was not their fault")
        }
        if severanceMin > 0 {
            return Plain(value: Self.span(severanceMin),
                         detail: severanceAfterYears > 0 ? "After \(Self.number(severanceAfterYears)) years, if it was not their fault" : "If it was not their fault")
        }
        return Plain(value: "None", detail: "")
    }

    public func illness(currency: Currency) -> Plain {
        guard sickEmployerShare > 0 && sickEmployerDays > 0 else {
            return Plain(value: currency.amount(0), detail: sickStateShare > 0 ? "The state pays, not you" : "Nobody has to pay")
        }
        let value = sickWeeklyCap > 0 ? "Flat rate" : sickEmployerShare >= 1 ? "Full pay" : "\(Figures.percent(sickEmployerShare, decimals: 0)) pay"
        let allYear = sickEmployerDays >= 260
        var parts: [String] = []
        if sickWaitingDays > 0 { parts.append("You pay from day \(Int(sickWaitingDays) + 1)") }
        if !allYear { parts.append("You pay the first \(Self.number(sickEmployerDays)) days") }
        if !allYear && sickStateShare > 0 { parts.append("Then the state pays") }
        if parts.isEmpty { parts.append("You pay while they are ill") }
        return Plain(value: value, detail: Self.sentences(parts))
    }
}
