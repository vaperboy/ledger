import Foundation
import GameCore
import Simulation

extension GameStore {
    func eventContext(_ phase: MBEventPhase, netWorthBefore: Double? = nil) -> MBEventContext? {
        guard let e = engine else { return nil }
        return MBEventContext(engine: e, phase: phase, netWorthBefore: netWorthBefore ?? e.dayHistory.netWorth.last ?? 0)
    }

    func post(_ e: MBEvent?) {
        guard let e else { return }
        let top: NavRoute? = path(for: tab).last
        if e.row == .marketEvent, top == .app(.market) { return }
        if e.row == .meetingResult, case .entity(_, .board)? = top { return }
        events.post(e)
    }

    func postSource(_ src: MBEventSource, phase: MBEventPhase = .action) {
        guard let ctx = eventContext(phase) else { return }
        post(MBEventRouter.event(for: src, ctx))
    }

    func drainJournal(_ phase: MBEventPhase, netWorthBefore: Double) {
        guard var e = engine, !e.journalIsEmpty, eventContext(phase, netWorthBefore: netWorthBefore) != nil else { return }
        let list: [JournalEntry] = e.takeJournal()
        engine = e
        let ctx = MBEventContext(engine: e, phase: phase, netWorthBefore: netWorthBefore)
        MBEventRouter.events(list, ctx).forEach { post($0) }
    }

    func postAnswer(message m: Message, label: String, answer a: DecisionAnswer, contractsBefore: Set<Int>) {
        guard let ctx = eventContext(.action) else { return }
        MBEventRouter.answerEvents(message: m, label: label, answer: a, contractsBefore: contractsBefore, ctx).forEach { post($0) }
    }

    func postAnswerExtras(message m: Message, answer a: DecisionAnswer, contractsBefore: Set<Int>) {
        postAnswer(message: m, label: "", answer: a, contractsBefore: contractsBefore)
    }

    func perform(_ a: MBEventAction, alarm: MBEvent? = nil) {
        switch a {
        case .answer(let id, let option):
            let m: Message? = engine?.state.messages.first { $0.id == id }
            let before: Set<Int> = Set(engine?.volumeContracts(companyID: m?.companyID ?? 0).map(\.id) ?? [])
            let r: DecisionAnswer? = act { $0.answerDecision(messageID: id, option: option) }
            if let r, r.applied, let m, let e = engine {
                postAnswer(message: m, label: e.displayText(m.options[option]["l"].string, companyID: m.companyID), answer: r, contractsBefore: before)
            }
        case .route(let r): push(r)
        case .company(let id, let s): openCompany(id, section: s)
        case .groupEntity(let c, let s): openGroupEntity(companyID: c, section: s)
        case .bank(let t): openBank(tab: t)
        case .message(let id): openMessage(id)
        case .app(let x): openApp(x)
        case .unlock(let p): goToUnlock(p)
        case .dismiss: break
        }
        if let id = alarm?.messageID {
            act { (e: inout GameEngine) -> Bool in e.markAlertShown(messageID: id); return true }
        }
    }

    func refreshCashStage(posting: Bool) {
        guard let e = engine else { return }
        let s: MBCashStage = e.state.cash < 0 ? .critical : (e.cashIsTight ? .low : .ok)
        if posting, s.rawValue > events.cashStage.rawValue { postSource(.cash(s)) }
        events.setCashStage(s)
    }

    func postWeatherWarnings() {
        guard let e = engine else { return }
        for w in e.bigWeatherWarnings() {
            let key: String = "wx-\(w.countryCode)-\(w.week)-\(w.kind)"
            guard postedWeather.insert(key).inserted else { continue }
            postSource(.weather(w))
        }
    }

    func postUnlocks() {
        guard var e = engine else { return }
        var prompts: [UnlockPrompt] = []
        for u in e.pendingUnlocks() {
            let name: String = e.state.company(u.companyID)?.name ?? "This company"
            prompts.append(UnlockPrompt(id: u.id, companyID: u.companyID, featureID: u.id, title: u.title, line: Self.unlockLine(u.id, name), hint: "", target: u.target))
            e.markUnlockShown(id: u.id, companyID: u.companyID)
        }
        for n in e.pendingNotices() where !prompts.contains(where: { $0.id == n.id }) {
            prompts.append(UnlockPrompt(id: n.id, companyID: 0, featureID: n.id, title: n.title, line: n.line, hint: CoachTours.covers(n.target) ? "" : n.hint, target: hasNoticeTarget(n.target) ? n.target : ""))
            e.markNoticeSeen(id: n.id)
        }
        guard !prompts.isEmpty else { return }
        engine = e
        prompts.forEach { postSource(.unlock($0)) }
    }

    func postCelebrations(_ list: [Celebration]) {
        for c in list {
            var shown: Celebration = c
            if c.kind == "trophy", let gold = MBRewardEvents.rollParts(c.reward)?.value, c.reward.hasSuffix("gold") {
                StoreSession.shared.receiveMilestoneGold(c.title, gold)
                if !StoreSession.shared.paysMilestoneGold {
                    shown.reward = ""
                    shown.detail += " Your gold arrives with the next server update."
                }
            }
            postSource(.celebration(shown))
        }
    }

    var showsGameOverPage: Bool {
        (gameOverShown && (engine?.state.isGameOver == true || gameOverPreview)) || TestHooks.shared.showGameOver
    }

    func startGameOver() {
        selectTab(.company)
        popToRoot(.company)
        events.beginGameOver()
        MBHaptics.play(.powerDown)
        MBSound.play(.powerDown)
        gameOverShown = false
    }

    func previewGameOver() {
        gameOverPreview = true
        startGameOver()
    }

    func restoreEvents() {
        guard let e = engine else { return }
        events.resetAll()
        gameOverShown = e.state.isGameOver
        events.saveKey = GameStore.saveID(e.state)
        drainJournal(.restore, netWorthBefore: 0)
        if let ctx = eventContext(.restore, netWorthBefore: 0) {
            for m in ctx.engine.state.messages where !m.alertShown && m.week >= ctx.engine.state.week - 1 {
                post(MBEventRouter.event(for: .message(m), ctx))
            }
            for a in events.storedAlarms() {
                let row: EventRow = EventRow(rawValue: a.row) ?? .otherNews
                let spec: MBEventSpec = MBEventCatalog.spec(row)
                var ev = MBEvent(id: a.id, level: .alarm, family: spec.family, title: a.title, text: a.text, amount: a.amount, currencyCode: ctx.engine.homeCurrencyCode, companyID: a.companyID)
                ev.row = row
                ev.feel = spec.feel
                ev.sound = spec.sound
                ev.arrivedDay = ctx.absoluteDay
                ev.alarm = MBAlarmContent(glyph: spec.glyph ?? spec.family.glyph, cost: a.amount, costSuffix: nil, paragraph: a.text)
                ev.choices = [MBEventChoice(title: "Understood", amount: nil, id: 0, style: .primary, action: .dismiss)]
                ev.persists = true
                post(ev)
            }
        }
        refreshCashStage(posting: false)
        postedWeather = []
    }
}
