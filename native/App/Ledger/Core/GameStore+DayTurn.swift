import SwiftUI
import UIKit
import Simulation

struct DayTurnPayload: Sendable {
    var result: DayResult
    var recap: RecapSummary?
    var home: HomeSummary?

    static func make(_ r: DayResult, seasonReady: Int) async -> DayTurnPayload {
        let home: HomeSummary = await HomeSummary.make(r.engine, cards: [], seasonReady: seasonReady)
        return DayTurnPayload(result: r, recap: r.digest.map { RecapSummary.make(r.engine, digest: $0) }, home: home)
    }
}

extension GameStore {
    var holdsHomeFigures: Bool {
        isDayTurning || recap != nil || events.stage != nil
    }

    func beginDayTurn(day: Int) {
        isDayTurning = true
        dayTurn.reset()
        dayTurn.set(.dusk)
        dayResult.begin(day: day)
        events.hold()
        ambient?.dayTurnBegan()
        MBHaptics.play(.dayTurn)
        MBSound.play(.dayTurn)
        turnTask = Task { @MainActor [weak self] in await self?.playDayTurn() }
    }

    private func playDayTurn() async {
        let reduced: Bool = motion?.reduceMotion == true
        while turnPayload == nil && !Task.isCancelled { await MBMotion.sleep(0.03) }
        guard !Task.isCancelled, let payload = turnPayload else { return }
        swapInDay()
        dayTurn.set(.posting)
        await dayResult.play(DayResultBrief.make(payload.result), reduced: reduced)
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
        StoreSession.shared.receiveDaily(boxes: claim.boxes.count, gold: claim.gold)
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
        }
        if recap == nil, let e = engine, let co = e.state.companies.first {
            let daily = turnPayload?.result.daily
            let net: Double = (daily?.moneyIn ?? 0) - (daily?.moneyOut ?? 0)
            spoken = MBMoneyFormat.parts(net, currency: e.currency(for: co), signed: true, short: false).spoken
        }
        let showsRecap: Bool = recap != nil
        turnPayload = nil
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
        guard let offer = engine?.dayOffer else {
            dayResult.close()
            return
        }
        let line: String? = act { (e: inout GameEngine) -> String? in e.answerDayOffer(take: take) } ?? nil
        if let line { postSource(.notice(title: offer.title, text: line, tone: "good", link: nil)) }
        dayResult.close()
    }

    func settleOpenOffer() {
        guard engine?.dayOffer != nil else { return }
        settleDayOffer(take: false)
    }

    func seasonRewardsReady() -> Int {
        SeasonModel.shared.pass.claimableCount(isPlus: premiumOpen)
    }
}
