import SwiftUI
import UIKit
import GameCore
import Simulation

enum DayHold: Equatable, Sendable {
    case alarm(title: String)
    case moment(title: String)
    case report

    var title: String {
        switch self {
        case .alarm: return "Read the alert first"
        case .moment: return "Close this first"
        case .report: return "Finish the report first"
        }
    }

    var tabTitle: String {
        switch self {
        case .alarm: return "See alert"
        case .moment: return "Close first"
        case .report: return "Report"
        }
    }

    var detail: String {
        switch self {
        case .alarm(let t), .moment(let t): return t
        case .report: return "The report is still open"
        }
    }

    var line: String { title + ": " + detail }
}

enum DayTurnTiming {
    static let stall: Double = 20
    static let tick: Double = 0.03
    static let longestTick: Double = 0.25
    static let afterClose: Double = 0.6
}

struct DayTurnWatch: Equatable, Sendable {
    private(set) var waited: Double = 0

    var stalled: Bool { waited > DayTurnTiming.stall }

    mutating func pass(_ seconds: Double) {
        waited += min(max(seconds, 0), DayTurnTiming.longestTick)
    }
}

struct DayTapGuard: Equatable, Sendable {
    private(set) var opensAt: Date = .distantPast

    mutating func close(at now: Date = Date()) {
        opensAt = now.addingTimeInterval(DayTurnTiming.afterClose)
    }

    func isShut(at now: Date = Date()) -> Bool {
        now < opensAt && opensAt.timeIntervalSince(now) <= DayTurnTiming.afterClose
    }
}

struct DayTurnPayload: Sendable {
    var result: DayResult
    var day: DayReportSummary
    var home: HomeSummary?

    static func make(_ r: DayResult, local: HomeLocal, seasonReady: Int) -> DayTurnPayload {
        let home: HomeSummary = HomeSummary.make(r.engine, local: local, cards: [], seasonReady: seasonReady)
        let day: DayReportSummary = DayReportSummary.make(r)
        return DayTurnPayload(result: r, day: day, home: home)
    }
}

extension GameStore {
    func leaveDayReport() -> String? {
        guard let id = dayReport?.id, leavingReportID != id else { return nil }
        leavingReportID = id
        return id
    }

    func finishDayReport(ads: AdCoordinator? = nil) {
        guard let report = dayReport else { return }
        let closed: Bool = report.closedWeek && !report.again
        dayReport = nil
        leavingReportID = nil
        holdNextDay()
        events.setCovered(false)
        if report.again { return }
        postSeriousEvents()
        if tab != .company || depth(.company) > 0 { selectTab(.company, resetRoot: true) }
        if closed { weekClosed(ads: ads) }
        noteFirstDays()
        requestRatingIfDue()
    }

    func reopenDayReport() {
        guard var again = lastDayReport, dayReport == nil, !isDayTurning, !isAdvancing else { return }
        again.again = true
        dayReport = again
        events.setCovered(true)
    }

    func holdNextDay() {
        dayTaps.close()
    }

    var nextDayShut: Bool {
        dayTaps.isShut() || events.stageTaps.isShut()
    }

    var holdsHomeFigures: Bool {
        isDayTurning || events.stage != nil
    }

    func beginDayTurn() {
        isDayTurning = true
        dayTurn.reset()
        dayTurn.enter(.dusk)
        if let e = engine { dayCover = DayCover.make(e) }
        events.holdForDay()
        ambient?.dayTurnBegan()
        MBHaptics.play(.dayTurn)
        MBSound.play(.dayTurn)
        turnTask = Task { @MainActor [weak self] in await self?.playDayTurn() }
    }

    var dayHold: DayHold? {
        if let a = events.stage ?? events.waitingAlarms.first, a.level == .alarm { return .alarm(title: a.title) }
        if let m = events.stage { return .moment(title: m.title) }
        if dayReport != nil { return .report }
        return nil
    }

    func pointAt(_ hold: DayHold) {
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
        switch hold {
        case .alarm:
            events.surfaceAlarm()
        case .moment, .report:
            break
        }
        tell(hold.title, hold.detail, tone: "warn")
    }

    private func playDayTurn() async {
        let reduced: Bool = motion?.reduceMotion == true
        var watch = DayTurnWatch()
        var seen: Date = Date()
        while turnPayload == nil && !Task.isCancelled {
            if watch.stalled {
                recoverStalledTurn()
                return
            }
            await MBMotion.sleep(DayTurnTiming.tick)
            watch.pass(MBMotion.elapsed(Date(), since: seen))
            seen = Date()
        }
        guard !Task.isCancelled, turnPayload != nil, dayTurn.phase == .dusk else { return }
        swapInDay()
        dayTurn.enter(.posting)
        if let cover = dayCover {
            await MBMotion.sleep(DayCoverTiming.remaining(shownFor: MBMotion.elapsed(Date(), since: cover.started), reduceMotion: reduced))
        }
        guard !Task.isCancelled, dayTurn.enter(.dawn) else { return }
        ambient?.dawn()
        events.releaseCards()
        await MBMotion.sleep(reduced ? 0.1 : 0.2)
        guard !Task.isCancelled else { return }
        finishDayTurn()
    }

    func abandonDayTurn() {
        gameGeneration += 1
        if dayReport != nil { dayReport = nil; events.setCovered(false) }
        dayCover = nil
        guard isAdvancing || isDayTurning || turnPayload != nil else { return }
        turnTask?.cancel()
        turnTask = nil
        turnPayload = nil
        pendingHome = nil
        idleWork = []
        events.endHold()
        dayTurn.enter(.idle)
        isAdvancing = false
        isDayTurning = false
        ambient?.dayTurned()
    }

    private func recoverStalledTurn() {
        Perf.event(.dayTurnStalled)
        abandonDayTurn()
        tell("The day didn't finish", "Tap Next day to try again.", tone: "warn")
    }

    func arrive(_ p: DayTurnPayload) {
        guard isDayTurning, turnPayload == nil, dayTurn.phase == .dusk else { return }
        turnPayload = p
    }

    private func swapInDay() {
        guard let p = turnPayload else { return }
        applyDay(p.result)
        grantDrops(p.result.claim)
        pendingHome = p.home
        dayTurn.openGate()
    }

    private func grantDrops(_ claim: DayClaim) {
        guard !claim.isEmpty else { return }
        StoreSession.shared.receiveDaily(boxes: claim.boxes, gold: claim.gold)
    }

    func skipDayTurn() {
        guard dayTurn.canSkip else { return }
        dayTurn.markSkipped()
        turnTask?.cancel()
        events.releaseCards()
        finishDayTurn()
    }

    func finishDayTurn() {
        guard isDayTurning else { return }
        forgetPageHistory()
        dayCover = nil
        dayTurn.enter(.idle)
        isAdvancing = false
        isDayTurning = false
        ambient?.dayTurned()
        let held: [MBEvent] = events.takeHeldToasts()
        if let r = turnPayload?.result { trackDayEnd(r) }
        if let p = turnPayload?.result.payment {
            postSource(.payment(amount: p.amount, from: p.from, companyID: 0), phase: .day)
        }
        if let f = turnPayload?.result.firstSale {
            postSource(.firstSale(amount: f.amount, from: f.from), phase: .day)
        }
        if let d = turnPayload?.day {
            dayReport = d
            lastDayReport = d
            events.setCovered(true)
        }
        queueDayDecisions()
        events.endHold()
        pendingHome = nil
        var spoken: String = ""
        if let e = engine, let co = e.state.companies.first {
            let daily = turnPayload?.result.daily
            let net: Double = (daily?.moneyIn ?? 0) - (daily?.moneyOut ?? 0)
            spoken = MBMoneyFormat.parts(net, currency: e.currency(for: co), signed: true, short: false).spoken
        }
        turnPayload = nil
        postSeriousEvents()
        let work = idleWork
        idleWork = []
        for w in work { w() }
        _ = held
        let day: Int = (engine?.state.day ?? 0) + 1
        let line: String = "Day \(day) of 7. Cash today \(spoken)."
        AccessibilityNotification.Announcement(line).post()
    }

    func settleDayOffer(take: Bool) {
        guard let offer = engine?.dayOffer else { return }
        let line: String? = act { (e: inout GameEngine) -> String? in e.answerDayOffer(take: take) } ?? nil
        if let line { postSource(.notice(title: offer.title, text: line, tone: "good", link: nil)) }
    }

    func seasonRewardsReady() -> Int {
        SeasonModel.shared.pass.claimableCount(isPlus: premiumOpen)
    }
}
