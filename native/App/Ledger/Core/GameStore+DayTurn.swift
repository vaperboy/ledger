import SwiftUI
import UIKit
import GameCore
import Simulation

enum DayHold: Equatable, Sendable {
    case alarm(title: String)
    case moment(title: String)
    case recap
    case decision(id: Int, title: String)

    var title: String {
        switch self {
        case .alarm: return "Read the alert first"
        case .moment: return "Close this first"
        case .recap: return "Finish the report first"
        case .decision: return "Decide first"
        }
    }

    var detail: String {
        switch self {
        case .alarm(let t), .moment(let t), .decision(_, let t): return t
        case .recap: return "The report is still open"
        }
    }

    var line: String { title + ": " + detail }
}

enum DayTurnTiming {
    static let stall: Double = 20
}

struct DayTurnPayload: Sendable {
    var result: DayResult
    var recap: RecapSummary?
    var day: DayReportSummary
    var home: HomeSummary?

    static func make(_ r: DayResult, local: HomeLocal, seasonReady: Int) -> DayTurnPayload {
        let home: HomeSummary = HomeSummary.make(r.engine, local: local, cards: [], seasonReady: seasonReady)
        let day: DayReportSummary = DayReportSummary.make(r)
        let recap: RecapSummary? = r.digest.map { (d: ReportDigest) -> RecapSummary in
            var s: RecapSummary = RecapSummary.make(r.engine, digest: d)
            s.day = day
            return s
        }
        return DayTurnPayload(result: r, recap: recap, day: day, home: home)
    }
}

extension GameStore {
    func finishDayReport() {
        dayReport = nil
        events.setCovered(false)
        postSeriousEvents()
        if tab != .company || depth(.company) > 0 { selectTab(.company, resetRoot: true) }
        requestRatingIfDue()
    }

    var holdsHomeFigures: Bool {
        isDayTurning || recap != nil || events.stage != nil
    }

    func beginDayTurn() {
        isDayTurning = true
        dayTurn.reset()
        dayTurn.set(.dusk)
        dayResult.begin()
        if let e = engine { dayCover = DayCover.make(e) }
        events.hold()
        ambient?.dayTurnBegan()
        MBHaptics.play(.dayTurn)
        MBSound.play(.dayTurn)
        turnTask = Task { @MainActor [weak self] in await self?.playDayTurn() }
    }

    var dayHold: DayHold? {
        if let a = events.stage ?? events.waitingAlarms.first, a.level == .alarm { return .alarm(title: a.title) }
        if let m = events.stage { return .moment(title: m.title) }
        if recap != nil || dayReport != nil { return .recap }
        if let id = blockingMessageID {
            let title: String = engine?.state.messages.first { (m: Message) -> Bool in m.id == id }?.title ?? ""
            return .decision(id: id, title: title.isEmpty ? "an open message" : title)
        }
        return nil
    }

    func pointAt(_ hold: DayHold) {
        MBHaptics.play(.refuse)
        MBSound.play(.refuse)
        switch hold {
        case .alarm:
            events.surfaceAlarm()
        case .moment, .recap:
            break
        case .decision(let id, _):
            openMessage(id)
        }
        tell(hold.title, hold.detail, tone: "warn")
    }

    private func playDayTurn() async {
        let reduced: Bool = motion?.reduceMotion == true
        let started: Date = Date()
        while turnPayload == nil && !Task.isCancelled {
            if MBMotion.elapsed(Date(), since: started) > DayTurnTiming.stall {
                recoverStalledTurn()
                return
            }
            await MBMotion.sleep(0.03)
        }
        guard !Task.isCancelled, turnPayload != nil else { return }
        swapInDay()
        dayTurn.set(.posting)
        if let cover = dayCover {
            let hold: Double = reduced ? DayCoverTiming.reduced : DayCoverTiming.minimum
            await MBMotion.sleep(max(0, hold - MBMotion.elapsed(Date(), since: cover.started)))
        }
        dayResult.skip()
        guard !Task.isCancelled else { return }
        dayTurn.set(.dawn)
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
        dayResult.skip()
        events.endHold()
        dayTurn.set(.idle)
        isAdvancing = false
        isDayTurning = false
    }

    private func recoverStalledTurn() {
        Perf.event(.dayTurnStalled)
        abandonDayTurn()
        tell("The day didn't finish", "Tap Next day to try again.", tone: "warn")
    }

    func arrive(_ p: DayTurnPayload) {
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
        dayResult.skip()
        events.releaseCards()
        finishDayTurn()
    }

    func finishDayTurn() {
        dayCover = nil
        dayTurn.set(.idle)
        isAdvancing = false
        isDayTurning = false
        ambient?.dayTurned()
        let held: [MBEvent] = events.takeHeldToasts()
        if let p = turnPayload?.result.payment {
            postSource(.payment(amount: p.amount, from: p.from, companyID: 0), phase: .day)
        }
        if let f = turnPayload?.result.firstSale {
            postSource(.firstSale(amount: f.amount, from: f.from), phase: .day)
        }
        events.endHold()
        pendingHome = nil
        var spoken: String = ""
        if let r = turnPayload?.recap {
            recap = r
            events.setCovered(true)
        } else if tutorialStep == nil, let d = turnPayload?.day {
            dayReport = d
            events.setCovered(true)
        }
        if recap == nil, let e = engine, let co = e.state.companies.first {
            let daily = turnPayload?.result.daily
            let net: Double = (daily?.moneyIn ?? 0) - (daily?.moneyOut ?? 0)
            spoken = MBMoneyFormat.parts(net, currency: e.currency(for: co), signed: true, short: false).spoken
        }
        let showsRecap: Bool = recap != nil
        turnPayload = nil
        queueDayDecisions()
        postSeriousEvents()
        let work = idleWork
        idleWork = []
        for w in work { w() }
        _ = held
        let day: Int = (engine?.state.day ?? 0) + 1
        let line: String = showsRecap ? "Day \(day) of 7. Week closed." : "Day \(day) of 7. Cash today \(spoken)."
        AccessibilityNotification.Announcement(line).post()
    }

    func replayRecap(kind: ReportKind, reportID: Int) {
        guard let e = engine, let d = e.reports(kind).first(where: { $0.id == reportID }).map({ e.reportDigest($0) }) else { return }
        recap = RecapSummary.make(e, digest: d).replaying()
        events.setCovered(true)
    }

    func settleDayOffer(take: Bool) {
        guard let offer = engine?.dayOffer else { return }
        let line: String? = act { (e: inout GameEngine) -> String? in e.answerDayOffer(take: take) } ?? nil
        if let line { postSource(.notice(title: offer.title, text: line, tone: "good", link: nil)) }
    }

    func settleOpenOffer() {
        guard engine?.dayOffer != nil else { return }
        settleDayOffer(take: false)
    }

    func seasonRewardsReady() -> Int {
        SeasonModel.shared.pass.claimableCount(isPlus: premiumOpen)
    }
}
