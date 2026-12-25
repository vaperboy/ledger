import XCTest

extension FeatureToursTests {

    private func drainPopups(firstWait: TimeInterval, limit: Int = 8) -> (seen: [String], problems: [String]) {
        var seen: [String] = []
        var problems: [String] = []
        var rounds = 0
        while rounds < limit {
            guard popupUp(seen.isEmpty ? firstWait : 3) else { break }
            rounds += 1
            let kinds: [String] = ["report-continue", "alarm-choice-0", "moment-continue", "alert-continue", "error-ok", "alarm-choice-0", "alarm-choice-0", "popup-close", "confirm-go"]
            let hs: [Hit] = hits()
            let kind: String = kinds.first { (k: String) -> Bool in hs.contains { $0.id == k } } ?? "unknown"
            seen.append(kind)
            problems.append(contentsOf: rawProblems("popup \(kind)"))
            if kind == "report-continue" {
                closePopup(prefer: ["report-continue"])
            } else if kind == "alarm-choice-0" {
                _ = tapID("alarm-choice-0", wait: 2)
                _ = waitPopupGone(3)
            } else {
                closePopup()
            }
            pause(0.5)
        }
        if popupUp() { problems.append("a popup is still up after \(rounds) closes (\(seen.last ?? "?"))") }
        return (seen, problems)
    }

    func testT20a_NextDayCover() {
        step("home: Next day shows the cover at once") {
            guard goTab("Home") else { return .fail("no Home tab") }
            guard tapID("next-day") else { return .fail("no next-day button") }
            let first: XCTAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            first.name = "cover-first"
            first.lifetime = .keepAlways
            add(first)
            pause(0.6)
            let attachment: XCTAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "cover-mid"
            attachment.lifetime = .keepAlways
            add(attachment)
            guard has("next-day-cover", wait: 0.5) || has("day-report", wait: 0) else { return .fail("no cover after the tap") }
            return .pass()
        }
        step("home: the day report opens with its result, closed money lines, and a line opens its detail") {
            guard has("day-report", wait: 8) else { return .fail("no day report after the cover") }
            guard has("day-report-total", wait: 2), has("day-report-balance", wait: 2) else { return .fail("no result or cash line") }
            pause(2.5)
            let attachment: XCTAttachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "report"
            attachment.lifetime = .keepAlways
            add(attachment)
            guard tapID("day-report-whole", wait: 3) else { return .fail("no way to the whole day") }
            guard let line = ids(prefix: "day-report-line-", wait: 2).first else { return .fail("no money line to tap") }
            guard tapID(line) else { return .fail("the money line did not tap") }
            guard has("day-report-detail-" + line.dropFirst("day-report-line-".count), wait: 2) else { return .fail("the money line opened no detail") }
            pause(2.0)
            snap("report-detail")
            guard tapID(line) else { return .fail("the open money line did not tap") }
            guard tapID("day-report-back", wait: 3) else { return .fail("no way back from the whole day") }
            return has("day-report-table", wait: 2) ? .pass() : .fail("the report is gone after closing the line")
        }
        step("home: the report closes back to Home") {
            guard tapID("report-continue", wait: 3) else { return .fail("no Back to Home button") }
            return homeVisible(4) ? .pass() : .fail("Home is not back: \(signature().text)")
        }
    }

    func dayNumber() -> Int? {
        let orb: XCUIElement = app.descendants(matching: .any)["next-day"].firstMatch
        guard orb.waitForExistence(timeout: 4) else { return nil }
        let value: String = orb.value as? String ?? ""
        let words: [Substring] = value.split(separator: " ")
        guard words.count > 1, words[0] == "Day" else { return nil }
        return Int(words[1])
    }

    func pixels() -> [UInt8] {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return [] }
        let wide: Int = 40
        let tall: Int = 80
        var data: [UInt8] = [UInt8](repeating: 0, count: wide * tall * 4)
        data.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            let context = CGContext(data: raw.baseAddress, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: tall))
        }
        return data
    }

    func alike(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard !a.isEmpty, a.count == b.count else { return 1 }
        let same: Int = zip(a, b).filter { (x: UInt8, y: UInt8) -> Bool in abs(Int(x) - Int(y)) < 8 }.count
        return Double(same) / Double(a.count)
    }

    func testT20d_TheDayFilmEndsWithTheDay() {
        for day in 1...10 {
            step("home: day \(day): one tap is one day, a double tap on Continue starts nothing") {
                guard goTab("Home") else { return .fail("no Home tab") }
                _ = drainPopups(firstWait: 0)
                guard goTab("Home"), let before = dayNumber() else { return .fail("no day number: \(signature().text)") }
                guard tapID("next-day", wait: 4) else { return .fail("Next day cannot be tapped: \(signature().text)") }
                if !has("day-report", wait: 25) { _ = tapID("alarm-choice-0", wait: 2) }
                guard has("day-report", wait: 5) else { return .fail("no day report") }
                let button: XCUIElement = app.buttons["report-continue"].firstMatch
                guard button.waitForExistence(timeout: 3) else { return .fail("no Continue") }
                pause(1)
                let report: [UInt8] = pixels()
                button.doubleTap()
                pause(1.6)
                let left: Double = alike(report, pixels())
                guard left < 0.8 else { return .fail("the day report is still drawn after Continue (\(left) alike)") }
                snap("after-day-\(day)")
                let state: String = probe()
                guard state.contains("films=0") else { return .fail("the day film still runs: \(state)") }
                guard !has("next-day-cover", wait: 0) else { return .fail("the day cover is still up") }
                let d = drainPopups(firstWait: 1)
                guard d.problems.isEmpty else { return .fail(d.problems.prefix(3).joined(separator: "; ")) }
                guard !d.seen.contains("report-continue") else { return .fail("a second day started by itself") }
                guard goTab("Home"), let after = dayNumber() else { return .fail("no day number after: \(signature().text)") }
                let want: Int = before == 7 ? 1 : before + 1
                return after == want ? .pass() : .fail("the day went from \(before) to \(after)")
            }
        }
    }

    func testT20_DayAndReports() {
        for day in 1...3 {
            step("home: Next day #\(day): report popups close and Home stays") {
                guard goTab("Home") else { return .fail("no Home tab") }
                let before: TourSig = signature()
                guard tapID("next-day") else { return .skip("no next-day button") }
                let d = drainPopups(firstWait: 6)
                _ = homeVisible(3)
                let after: TourSig = signature()
                var problems: [String] = d.problems
                if !before.same(after, strictText: false) { problems.append("screen changed: \(before.text) -> \(after.text)") }
                return problems.isEmpty ? .pass(d.seen.isEmpty ? "no popup that day" : "popups: " + d.seen.joined(separator: ",")) : .fail(problems.prefix(3).joined(separator: "; "))
            }
        }
        step("home: Play week: day reports close and Home stays") {
            guard goTab("Home") else { return .fail("no Home tab") }
            let before: TourSig = signature()
            guard tapID("next-day", wait: 5) else { return .skip("no next-day button") }
            var seen: [String] = []
            var problems: [String] = []
            for _ in 0..<6 {
                let day = drainPopups(firstWait: 4, limit: 3)
                seen += day.seen
                problems += day.problems
                guard tapID("next-day", wait: 4) else { break }
            }
            let d = drainPopups(firstWait: seen.contains("report-continue") ? 8 : 75, limit: 10)
            seen += d.seen
            problems += d.problems
            if seen.isEmpty { return .fail("no report or popup within 75 s of Play week (\(signature().text))") }
            _ = homeVisible(3)
            let after: TourSig = signature()
            if !before.same(after, strictText: false) { problems.append("screen changed: \(before.text) -> \(after.text)") }
            return problems.isEmpty ? .pass("popups: " + seen.joined(separator: ",")) : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("reward: Claim on a ready goal pays it and keeps Goals") {
            guard goTab("Home"), tapID("home-goals", wait: 3, search: true) else { return .fail("no goals pill on Home") }
            guard has("goals-app", wait: 3) else { return .fail("the goals pill opened no Goals: \(signature().text)") }
            guard tapID("goals-tab-Missions", wait: 3) else { backToTabs(); return .fail("no Missions tab on Goals: \(signature().text)") }
            guard let claim = bringIn({ $0.id.hasPrefix("claim-ladder:") && $0.type == .button }, wait: 3, search: true) else {
                backToTabs(); return .fail("no Claim on Goals although a ready goal is seeded")
            }
            touch(claim)
            var problems: [String] = []
            let paid: Bool = find(wait: 1, { $0.label.hasPrefix("Paid") }) != nil
            if popupUp(1) { closePopup(); _ = waitPopupGone(3) }
            var gone = false
            let end: Date = Date().addingTimeInterval(4)
            while !gone && Date() < end {
                gone = !has(claim.id)
                if !gone { pause(0.4) }
            }
            if !gone { problems.append("\(claim.id) is still there after claiming") }
            if !has("goals-app", wait: 1) { problems.append("claiming left Goals: \(signature().text)") }
            backToTabs()
            return problems.isEmpty ? .pass(paid ? "Paid line shown" : "claimed") : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("home: health after the days played") { health("Home after days", title: false) }
    }

    func inboxSegment(_ seg: String) -> Bool {
        tapWhere(wait: 3) { $0.type == .button && ($0.id == "segment-\(seg)" || $0.label == seg || $0.label.hasPrefix(seg + ",") || $0.label.hasPrefix(seg + " ")) }
    }

    func inboxWithDecision() -> Int? {
        guard openPhoneApp("Inbox"), let n = waitingNumber(), n > 0 else { return nil }
        return n
    }

    func testT21c_GoalsLook() {
        step("goals look: Missions, Battle Pass and a claim") {
            guard goTab("Home"), tapID("home-goals", wait: 3, search: true) else { return .skip("Goals not reachable") }
            guard has("goals-app", wait: 3) else { return .fail("no Goals screen") }
            guard tapID("goals-tab-Missions", wait: 3) else { backToTabs(); return .fail("no Missions tab") }
            pause(1.2)
            snap("goals-missions")
            if let claim = bringIn({ $0.id.hasPrefix("claim-ladder:") && $0.type == .button }, wait: 3, search: true) {
                touch(claim)
                pause(0.5)
                snap("goals-claim-paid")
                pause(2.0)
            }
            for _ in 0..<3 { dragPage(-600) }
            pause(0.8)
            snap("goals-missions-end")
            guard tapID("goals-tab-Pass", wait: 3) else { backToTabs(); return .fail("no Battle Pass tab") }
            pause(1.5)
            snap("goals-pass-top")
            dragPage(-420)
            pause(1.0)
            snap("goals-pass-scrolled")
            for _ in 0..<4 { dragPage(-600) }
            pause(1.0)
            snap("goals-pass-end")
            backToTabs()
            return .pass()
        }
    }

    func testT21b_InboxLook() {
        step("inbox look: list, answer page, group, full message, News") {
            guard openPhoneApp("Inbox") else { return .skip("Inbox not reachable") }
            _ = inboxSegment("All")
            pause(1.0)
            snap("inbox-list-all")
            _ = inboxSegment("Needs you")
            pause(1.0)
            snap("inbox-list-needs-you")
            if openInboxQuestion() {
                pause(0.6)
                snap("inbox-answer-page")
                _ = answerDecisionCard()
                pause(1.0)
                snap("inbox-after-answer")
            }
            if let group = bringIn({ $0.id == "inbox-group" }, wait: 2, search: true) {
                touch(group)
                pause(2.0)
                snap("inbox-group-open")
                closePopup()
                pause(0.6)
            }
            _ = inboxSegment("All")
            if tapID("inbox-row", wait: 3) {
                pause(2.0)
                snap("inbox-full-message")
                closePopup()
                pause(0.6)
            }
            guard tapID("phone-tab-News", wait: 3) else { return .fail("no News tab") }
            pause(1.0)
            snap("news-world")
            if tapID("news-row", wait: 2) {
                pause(2.0)
                snap("news-story")
                closePopup()
                pause(0.6)
            }
            for part in ["players", "weather"] where tapID("news-section-" + part, wait: 2) {
                pause(1.0)
                snap("news-" + part)
            }
            return .pass("screenshots taken")
        }
    }

    private func decisionCardOnScreen() -> String? {
        find { $0.id == "decision-panel" || $0.id == "home-decision-question" || $0.id.hasPrefix("home-decision-option-") || $0.id == "home-decisions-waiting" }?.id
    }

    private func leftoverAfterChoice() -> String? {
        find { $0.id == "event-toast" || $0.id == "decision-result" || $0.id == "moment-continue" || $0.id == "alert-continue" }?.id
    }

    private func stageTitle() -> String? {
        find { $0.id == "alarm-title" }?.label
    }

    private func answerStage() -> Bool {
        guard find(wait: 3, { $0.id.hasPrefix("alarm-choice-") && $0.type == .button }) != nil else { return false }
        let title: String? = stageTitle()
        for n in 0..<4 {
            guard let choice = find(wait: 1, { $0.id == "alarm-choice-\(n)" && $0.type == .button }) else { continue }
            touch(choice)
            pause(1.5)
            if stageTitle() != title { return true }
            if let again = find(wait: 1, { $0.id == "alarm-choice-\(n)" && $0.type == .button }) { hold(again, 1.8); pause(1.0) }
            if stageTitle() != title { return true }
        }
        return true
    }

    func testT21c_OneDecisionCard() {
        step("events: Home shows no decision card") {
            guard goTab("Home") else { return .fail("no Home") }
            pause(1.0)
            guard bringIn({ (h: Hit) -> Bool in h.id == "decision-panel" || h.id == "home-decision-question" || h.id == "home-decisions-waiting" }, wait: 2, search: true) == nil else {
                return .fail("a decision card is on Home: \(signature().text)")
            }
            snap("events-home-clean")
            return .pass()
        }
        var waitingBefore = 0
        step("events: the waiting events are listed in the Inbox") {
            guard let n = inboxWithDecision() else { return .fail("no event waiting in the Inbox although several are seeded") }
            guard inboxSegment("Needs you"), bringIn({ $0.id == "inbox-question" }, wait: 4, search: true) != nil else { return .fail("no event card in Needs you: \(signature().text)") }
            waitingBefore = n
            backToTabs()
            return .pass("\(n) waiting")
        }
        step("events: Next day shows the day report first and no event over it") {
            guard goTab("Home"), tapID("next-day", wait: 4) else { return .fail("no Next day button") }
            guard find(wait: 75, { $0.id == "report-continue" }) != nil else { return .fail("no day report after Next day: \(signature().text)") }
            if let id = decisionCardOnScreen() { return .fail("an event card (\(id)) shows over the day report") }
            if has("alarm-choice-0") { return .fail("the full-screen event shows over the day report") }
            return .pass()
        }
        step("events: Continue brings the serious event on the full-screen stage") {
            guard tapID("report-continue", wait: 3) else { return .fail("no Continue on the day report") }
            guard find(wait: 15, { $0.id.hasPrefix("alarm-choice-") }) != nil else { return .fail("no full-screen event after Continue: \(signature().text)") }
            if let id = decisionCardOnScreen() { return .fail("the decision card (\(id)) shows beside the full-screen event: events come one at a time") }
            pause(1.0)
            snap("events-serious-stage")
            return .pass()
        }
        step("events: answering a serious event shows nothing afterwards; the next waiting one follows") {
            var answered: [String] = []
            while answered.count < 8, let title = stageTitle() {
                guard answerStage() else { return .fail("no answer on the full-screen event '\(title)'") }
                pause(1.5)
                if stageTitle() == title { return .fail("'\(title)' is still up after answering") }
                if let id = leftoverAfterChoice() { return .fail("something showed after answering '\(title)': \(id)") }
                answered.append(title)
            }
            if stageTitle() != nil { return .fail("serious events keep coming after \(answered.count) answers") }
            return answered.isEmpty ? .fail("no full-screen event to answer") : .pass(answered.joined(separator: " / "))
        }
        step("events: the normal event comes next as the decision card, with answers") {
            guard find(wait: 15, { $0.id == "popup-card" }) != nil else { return .fail("no pop-up after the full-screen event: \(signature().text)") }
            guard has("decision-panel", wait: 3) else { return .fail("the pop-up is not the decision card: \(signature().text)") }
            guard find(wait: 2, { $0.id.hasPrefix("home-decision-option-") && $0.type == .button }) != nil else { return .fail("the card shows no answers") }
            if hits().filter({ $0.id == "decision-panel" }).count != 1 { return .fail("more than one decision card at once") }
            pause(1.0)
            snap("events-normal-card")
            return .pass()
        }
        step("events: answering the card shows its result, then nothing") {
            guard let opt = find(wait: 2, { $0.id.hasPrefix("home-decision-option-") && $0.type == .button }) else { return .fail("no answer on the card") }
            touch(opt)
            if has("home-decision-confirm", wait: 1.5) { tapID("home-decision-confirm") }
            if has("decision-next", wait: 2) { tapID("decision-next") }
            pause(1.5)
            if has("decision-panel") { return .fail("the card is still up after answering: \(signature().text)") }
            if let id = leftoverAfterChoice() { return .fail("something showed after the answer: \(id)") }
            return .pass()
        }
        step("events: the answered events leave the Inbox and the waiting count drops") {
            guard let after = inboxWithDecision() else { return .fail("the Inbox shows no waiting events although others are still unanswered") }
            return after < waitingBefore ? .pass("waiting \(waitingBefore) -> \(after)") : .fail("waiting count \(waitingBefore) -> \(after)")
        }
    }

    func testT21_Inbox() {
        var opened = false
        step("inbox: opens with rows or an empty state") {
            guard openPhoneApp("Inbox") else { return lastOpenWhy == "hidden" ? .skip("Inbox locked by the unlock ladder") : .fail("no Inbox tile: \(lastOpenWhy)") }
            opened = true
            let rows: Int = hits().filter { $0.id == "inbox-row" }.count
            return .pass("rows on screen: \(rows), waiting: \(waitingNumber() ?? 0)")
        }
        step("inbox: health") { opened ? health("Inbox") : .skip("Inbox not opened") }
        step("inbox: Needs you / Handled / All tabs switch and show their rows") {
            guard opened, openPhoneApp("Inbox") else { return .skip("Inbox not opened") }
            var counts: [String] = []
            for seg in ["Needs you", "Handled", "All"] {
                guard inboxSegment(seg) else { return .fail("no '\(seg)' tab: " + tabState()) }
                pause(0.5)
                counts.append("\(seg)=\(hits().filter { $0.id == "inbox-row" }.count)")
            }
            _ = inboxSegment("Needs you")
            return .pass(counts.joined(separator: " ") + ", waiting \(waitingNumber() ?? 0)")
        }
        step("inbox: Handled rows say who handled them; Needs you holds no handled row") {
            guard opened, openPhoneApp("Inbox") else { return .skip("Inbox not opened") }
            guard inboxSegment("Handled") else { return .fail("no Handled tab") }
            _ = find(wait: 4) { $0.label.contains("Handled by ") }
            let handled: [String] = allTexts().map { $0.text }.filter { $0.contains("Handled by ") }
            _ = inboxSegment("Needs you")
            _ = find(wait: 4) { $0.label.hasPrefix("Status: Decide") }
            let leaked: Int = allTexts().filter { $0.text.contains("Handled by ") }.count
            if leaked > 0 { return .fail("\(leaked) 'Handled by' row(s) are in Needs you") }
            return handled.isEmpty ? .fail("no 'Handled by' row although one is seeded") : .pass("\(handled.count) handled, e.g. \(handled[0].prefix(60))")
        }
        roundTrip("inbox: open a message, closing the detail keeps the Inbox", prepare: { openPhoneApp("Inbox") && inboxSegment("Handled") }) { tapID("inbox-row", wait: 4) }
        var waiting: Int? = nil
        step("inbox: the seeded decisions are waiting") {
            waiting = inboxWithDecision()
            return waiting.map { .pass("\($0) waiting") } ?? .fail("no decision waiting although several are seeded")
        }
        step("inbox: answer inline in the list -> nothing shows afterwards, the waiting count drops") {
            guard let before = inboxWithDecision(), inboxSegment("Needs you") else { return .fail("no decision waiting although several are seeded") }
            guard let opt = bringIn({ $0.id == "inbox-inline-option" && $0.type == .button && $0.label == "Payment plan" }, wait: 3, search: true) else {
                return .fail("no inline answer on the seeded tax bill: \(signature().text)")
            }
            touch(opt)
            var problems: [String] = []
            if popupUp(1.5), has("confirm-go") { closePopup(prefer: ["confirm-go"]) }
            pause(1.5)
            if let toast = find(wait: 1, { $0.id == "event-toast" }) { problems.append("a toast shows after answering: \(toast.label.prefix(50))") }
            if popupUp(1) { problems.append("a pop-up shows after answering: \(signature().text)") }
            let after: Int = waitingNumber() ?? 0
            if after >= before { problems.append("waiting count \(before) -> \(after): the list did not update") }
            return problems.isEmpty ? .pass("waiting \(before) -> \(after)") : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("inbox: Answer opens the one answer page -> nothing shows afterwards, the card goes, the waiting count drops") {
            guard let before = inboxWithDecision(), inboxSegment("Needs you") else { return .fail("no decision waiting although several are seeded") }
            guard let question = bringIn({ $0.id == "inbox-question-text" }, wait: 4, search: true) else { return .fail("no decision card in Needs you: \(signature().text)") }
            var problems: [String] = rawProblems("inbox decision card")
            guard openInboxQuestion() else { return .fail("Answer does not open the answer page: \(signature().text)") }
            guard answerDecisionCard() else { return .fail("the answer page shows no answers: \(signature().text)") }
            pause(1.5)
            if find(wait: 1, { $0.id == "decision-result" }) != nil { problems.append("a result line shows after answering") }
            if find(wait: 1, { $0.id == "event-toast" }) != nil { problems.append("a toast shows after answering") }
            if find(wait: 1, { $0.id == "inbox-question-text" && $0.label == question.label }) != nil { problems.append("the answered card is still listed: \(question.label.prefix(50))") }
            let after: Int = waitingNumber() ?? 0
            if after >= before { problems.append("waiting count \(before) -> \(after): the list did not update") }
            return problems.isEmpty ? .pass("waiting \(before) -> \(after)") : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("home: no decision card on Home however many events wait") {
            guard goTab("Home") else { return .fail("no Home") }
            pause(1.0)
            guard bringIn({ (h: Hit) -> Bool in h.id == "decision-panel" || h.id == "home-decision-question" || h.id == "home-decisions-waiting" }, wait: 2, search: true) == nil else {
                return .fail("a decision card is on Home: \(signature().text)")
            }
            return homeVisible(3) ? .pass() : .fail("not on Home: \(signature().text)")
        }
    }

    func openInboxQuestion() -> Bool {
        guard let button = bringIn({ $0.id == "inbox-question-answer" && $0.type == .button }, wait: 4, search: true) else { return false }
        touch(button)
        return has("decision-panel", wait: 3)
    }

    func answerDecisionCard() -> Bool {
        guard let opt = find(wait: 3, { $0.id.hasPrefix("home-decision-option-") && $0.type == .button }) else { return false }
        touch(opt)
        if has("home-decision-confirm", wait: 1.5) { tapID("home-decision-confirm") }
        if has("decision-next", wait: 2) { tapID("decision-next") }
        return true
    }

    private func holdReceipt(_ name: String, prepare: () -> Bool, hold id: String) {
        step(name) {
            toastCleanup()
            guard prepare() else { return .skip("screen not reachable in this game") }
            let before: TourSig = signature()
            guard let button = find(wait: 3, { $0.id == id && $0.type == .button }) else { return .fail("no \(id) button: " + tabState()) }
            hold(button, 1.8)
            if popupUp(1), has("confirm-go") { _ = tapID("confirm-go") }
            guard let receipt = find(wait: 3, { $0.id == "receipt" }) else { return .fail("no receipt within 3 s of holding \(id)") }
            tapCenter(receipt)
            pause(0.5)
            if has("receipt") { return .fail("the receipt did not close") }
            let after: TourSig = signature()
            if before.back && !after.back { return .fail("closing the receipt popped the screen to a root: \(before.text) -> \(after.text)") }
            return health(name)
        }
    }

    private func openBuyableMachine() -> Bool {
        guard openPhoneApp("Marketplace"), tapID("mk-filter", wait: 5), tapID("mk-chip-Machines", wait: 3), tapBack() else { return false }
        var tried: [String] = []
        for _ in 0..<6 {
            let untried: (Hit) -> Bool = { $0.id.hasPrefix("mk-listing-e") && $0.type == .button && !tried.contains($0.id) }
            guard let card = bringIn(untried, wait: 3, search: true) else { break }
            tried.append(card.id)
            touch(card)
            if find(wait: 3, { $0.id == "mk-buy" && $0.type == .button && $0.enabled }) != nil { return true }
            if !tapBack() { break }
        }
        return !tried.isEmpty
    }

    func testT22_ShopsAndInsurance() {
        holdReceipt("marketplace: Buy holds to the receipt, the receipt closes and keeps the listing",
                    prepare: { openBuyableMachine() }, hold: "mk-buy")
        holdReceipt("airstay: Rent holds to the receipt, the receipt closes and keeps the listing",
                    prepare: { openPhoneApp("AirStay") && tapPrefix("stay-listing-", wait: 5) }, hold: "stay-rent")
        step("atlas: a covered policy opens its page and goes back to Atlas") {
            guard openPhoneApp("Insurance"), tapPrefix("atlas-cancel-", wait: 5) else { return .skip("no covered policy") }
            guard has("atlas-cancel", wait: 4), tapID("back-button", wait: 2) else { return .fail("the covered policy page did not open or has no back button") }
            return has("atlas-home", wait: 4) ? .pass() : .fail("back did not return to Atlas: \(signature().text)")
        }
        step("atlas: a policy card opens its hold-to-buy page") {
            guard openPhoneApp("Insurance"), tapPrefix("atlas-policy-", wait: 5) else { return .skip("no policy card") }
            return has("atlas-confirm", wait: 4) ? health("atlas policy") : .fail("no hold-to-buy after opening a cover")
        }
    }

    private func openBankAccount(_ acc: String) -> Bool {
        guard openPhoneApp("Bank") else { return false }
        return backToBankAccount()
    }

    private func backToBankAccount() -> Bool {
        if has("bank-balance", wait: 2) { return true }
        if has("bank-tab-Account", wait: 1) { _ = tapID("bank-tab-Account") } else { _ = tapBack() }
        return has("bank-balance", wait: 4)
    }

    private func bankTab(_ t: String) -> Bool {
        if t == "Account" { return backToBankAccount() }
        return tapID("bank-tab-" + t, wait: 3, search: true)
    }

    func testT23_Bank() {
        step("bank: opens straight on the account, no landing page") {
            guard openPhoneApp("Bank") else { return lastOpenWhy == "hidden" ? .skip("Bank locked by the unlock ladder") : .fail("no Bank tile: \(lastOpenWhy)") }
            if !has("bank-balance", wait: 4) { return .fail("the Bank did not open on the account: " + tabState()) }
            if !ids(prefix: "bank-pick-").isEmpty { return .fail("a landing page is still in front of the account") }
            let h: R = health("bank account")
            swipeBackFromEdge()
            return gridUp(4) ? h : .fail("an edge swipe from the account did not return to the app grid: \(signature().text)")
        }
        for t in ["Account", "Loans", "Tax", "Statements"] {
            step("bank personal: \(t) tab opens and is clean") {
                guard openBankAccount("personal") else { return .skip("no personal account") }
                guard bankTab(t) else { return .fail("no '\(t)' tab: " + tabState()) }
                pause(0.5)
                return health("bank \(t)")
            }
        }
        step("bank: one account for you and everything you run, no company accounts") {
            guard openPhoneApp("Bank") else { return .skip("no Bank tile") }
            guard openBankAccount("personal"), bankTab("Statements") else { return .fail("the account has no Statements tab: " + tabState()) }
            pause(0.5)
            let chips: [String] = ids(prefix: "bank-statement-account-")
            if !chips.isEmpty { return .fail("statements still switch between accounts: " + chips.joined(separator: ",")) }
            if onScreenText("Cash of ") || onScreenText("company account") { return .fail("the bank still talks about a company account: \(signature().text)") }
            return health("bank one account")
        }
        step("bank: Loans shows what the bank offers, secured and unsecured") {
            guard openBankAccount("personal"), bankTab("Loans") else { return .skip("no Loans tab") }
            guard find(wait: 4, { $0.id == "bank-offer-unsecured" }) != nil, find(wait: 2, { $0.id == "bank-offer-secured" }) != nil else { return .fail("the loan list does not show both offers: \(signature().text)") }
            return health("bank loan offers")
        }
        step("bank: Tax shows what is due, the profit rate and losses carried over") {
            guard openBankAccount("personal"), bankTab("Tax") else { return .skip("no Tax tab") }
            guard find(wait: 4, { $0.id == "bank-tax-due" }) != nil, find(wait: 2, { $0.id == "bank-tax-figures" }) != nil else { return .fail("no tax page: \(signature().text)") }
            guard onScreenText("Losses carried over") else { return .fail("the tax page does not show carried-over losses") }
            return health("bank tax")
        }
        step("market invest: Buy -> asset -> amount -> hold to buy fills the order") {
            guard openPhoneApp("Invest"), tapID("market-tab-Invest", wait: 4) else { return .skip("no Invest app") }
            guard tapID("invest-buy", wait: 4) else { return .fail("no Buy on Invest: \(signature().text)") }
            guard tapPrefix("trade-asset-", wait: 4) else { return .fail("no asset to buy: \(signature().text)") }
            guard let field = find(wait: 3, { $0.id == "ticket-amount" || $0.type == .textField }) else { return .fail("the ticket has no amount field") }
            var focused: Bool = false
            var attempts: Int = 0
            while !focused && attempts < 3 {
                if attempts == 0 { _ = touch(field) } else { app.textFields.firstMatch.tap() }
                let end: Date = Date().addingTimeInterval(2.5)
                while app.keyboards.count == 0 && Date() < end { pause(0.2) }
                focused = app.keyboards.count > 0
                attempts += 1
            }
            guard focused else { return .fail("tapping the amount field did not raise the keyboard: \(signature().text)") }
            app.typeText("500")
            guard let typing = find(wait: 2, { (h: Hit) -> Bool in h.type == .textField }),
                  tapWhere(wait: 2, { (h: Hit) -> Bool in h.type == .button && (h.label == "Done" || h.id == "field-done") && abs(h.frame.midY - typing.frame.midY) < 40 }) else { return .fail("the amount field offers no Done to close the keyboard: \(signature().text)") }
            guard keyboardGone(3) else { return .fail("Done on the amount field left the keyboard up") }
            var problems: [String] = []
            if case .fail(let m) = primaryInView("confirm-open") { problems.append("ticket: " + m) }
            problems.append(contentsOf: rawProblems("market ticket"))
            if find(wait: 1, { $0.id == "ticket-refusal" }) != nil { return .fail("the ticket refused 500: \(signature().text)") }
            guard let go = find(wait: 3, { $0.id == "confirm-open" || ($0.label.hasPrefix("Buy") && $0.frame.height >= 30) }) else { return .fail("no buy button on the ticket: " + tabState()) }
            _ = hold(go, 1.6)
            guard find(wait: 6, { $0.label.localizedCaseInsensitiveContains("Filled") }) != nil || !popupUp(2) else { return .fail("the order was not filled: \(signature().text)") }
            var n = 0
            while popupUp(1) && n < 3 { closePopup(); n += 1 }
            return problems.isEmpty ? .pass("now \(signature().text)") : .fail(problems.prefix(3).joined(separator: "; "))
        }
        step("bank: loan chat -> amount -> agreement -> papers -> hold to sign") {
            var stage: String = "open the Loans tab"
            func failed(_ m: String) -> R { .fail("at step '\(stage)': \(m)") }
            func answerWith(_ prefix: String, wait: TimeInterval) -> Bool {
                guard let h = answerInPane({ (x: Hit) -> Bool in x.type == .button && x.label.hasPrefix(prefix) }, wait: wait) else { return false }
                return touch(h)
            }
            guard openBankAccount("personal"), bankTab("Loans") else { return .skip("no Loans tab") }
            stage = "tap Apply for a loan"
            guard tapID("bank-apply-loan", wait: 3) else { return .skip("no Apply for a loan button") }
            if onScreenText("would not lend") { return .pass("the bank refused this borrower and said so") }
            stage = "choose an amount"
            guard answerWith("Choose an amount", wait: 25) else { return failed("the offer has no 'Choose an amount' answer") }
            stage = "pick 50%"
            guard let half = answerInPane({ (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("50%") }, wait: 4), touch(half) else { return failed("no 50% answer on the amount step") }
            stage = "Continue on the amount step"
            guard let next = answerInPane({ (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Continue") }, wait: 4), touch(next) else { return failed("no Continue on the amount step") }
            pause(1.0)
            attachSettledScreen("chat-offer-card")
            stage = "agreement: Use the name"
            guard answerWith("Put the loan in my name", wait: 25) else { return failed("the agreement asks for no name") }
            let signs: (Hit) -> Bool = { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Sign the loan") }
            stage = "papers: proof of income"
            if find(wait: 3, { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Bank statements") }) != nil {
                guard answerWith("Bank statements", wait: 3) else { return failed("Bank statements is not tappable") }
            }
            var papers = 0
            while papers < 3 && find(signs) == nil {
                guard find(wait: 3, { $0.id.hasPrefix("chat-answer-") && $0.type == .button }) != nil else { break }
                let answers: [Hit] = hits().filter { $0.id.hasPrefix("chat-answer-") && $0.type == .button && !signs($0) }
                    .sorted { (a: Hit, b: Hit) -> Bool in (Int(a.id.dropFirst(12)) ?? 0) < (Int(b.id.dropFirst(12)) ?? 0) }
                guard let strongest = answers.last, tapID(strongest.id) else { break }
                papers += 1
                pause(0.5)
            }
            var problems: [String] = rawProblems("loan chat")
            stage = "papers: Sign the loan"
            guard tapLabel("Sign the loan", wait: 4) else { return failed("no 'Sign the loan' after the papers; answers: " + ids(prefix: "chat-answer-").joined(separator: ",")) }
            let isSign: (Hit) -> Bool = { (h: Hit) -> Bool in h.id == "confirm-go" }
            guard bringIn(isSign, wait: 3) != nil, let sign = settled(isSign) else { return failed("Sign the loan opens no confirm card") }
            if case .fail(let m) = primaryInView("confirm-go") { problems.append(m) }
            stage = "confirm the signing"
            _ = tapCenter(sign)
            var n = 0
            while popupUp(n == 0 ? 4 : 1) && n < 3 { closePopup(); n += 1 }
            if find(wait: 5, { $0.label.localizedCaseInsensitiveContains("Turned down") }) != nil {
                let said: String = allTexts().map { $0.text }.filter { $0.count > 12 && $0.count < 200 }.suffix(4).joined(separator: " | ")
                return failed("the bank turned down valid papers: \(said)")
            }
            guard has("bank-apply-loan", wait: 4) || find(wait: 1, { $0.id.hasPrefix("bank-loan-") }) != nil else {
                let chat: String = allTexts().map { $0.text }.filter { $0.count > 12 && $0.count < 200 }.suffix(10).joined(separator: " | ")
                return failed("signing left the loan chat open; answers: \(ids(prefix: "chat-answer-").joined(separator: ",")); last texts: \(chat)")
            }
            return problems.isEmpty ? .pass("ended on \(signature().text)") : .fail(problems.prefix(3).joined(separator: "; "))
        }
    }

    func testT04_NewCompany() {
        func openNewCompany() -> Bool {
            guard goTab("Group"), tapID("group-add", wait: 4, search: true), tapID("group-add-company", wait: 4) else { return false }
            return find(wait: 5, { $0.id.hasPrefix("trade-") && $0.type == .button }) != nil
        }
        func toSetup() -> Bool {
            if has("new-company-review", wait: 1) { return true }
            guard openNewCompany(), tapWhere(wait: 4, { $0.type == .button && $0.enabled && $0.id.hasPrefix("trade-") }) else { return false }
            guard tapEnabled("new-company-start", wait: 3) else { return false }
            app.leaveFoundingMap()
            return has("new-company-review", wait: 4)
        }
        step("new company: Group > Add > New company opens the trade table, Back returns to Group") {
            guard openNewCompany() else { return .fail("Group > Add > New company shows no trades: " + tabState()) }
            pause(1.8)
            snap("founding-trades")
            let h: R = health("new company trades")
            guard tapBack() else { return .fail("no Back on the trade table") }
            return has("group-add", wait: 4) ? h : .fail("Back did not return to Group: \(signature().text)")
        }
        step("new company: a trade and Continue show the set-up with Review in view") {
            guard toSetup() else { return .fail("could not reach the set-up step: " + tabState()) }
            var problems: [String] = []
            pause(2.0)
            snap("founding-setup")
            app.swipeUp(velocity: .slow)
            pause(1.5)
            snap("founding-setup-end")
            if case .fail(let m) = primaryInView("new-company-review") { problems.append(m) }
            if case .fail(let m) = health("new company set-up") { problems.append(m) }
            return problems.isEmpty ? .pass() : .fail(problems.joined(separator: "; "))
        }
        step("new company: Review, Found, the founding moment, Continue lands on the new company") {
            guard toSetup() else { return .skip("set-up step not reachable") }
            guard tapEnabled("new-company-review", wait: 3) else { return .fail("the set-up step cannot go on (blocked?)") }
            app.walkToFoundingSign()
            guard has("new-company-pay", wait: 4) else { return .fail("no sign step (new-company-pay): \(signature().text)") }
            var problems: [String] = []
            pause(2.0)
            snap("founding-review")
            if tapID("founding-details", wait: 3, search: true) || tapWhere(wait: 2, search: true, { $0.label.hasSuffix("all price details.") }) {
                pause(1.5)
                snap("founding-details")
                if !has("founding-details-sheet", wait: 2) { problems.append("the details row opened no sheet") }
                if !tapID("popup-close", wait: 2) { problems.append("the details sheet has no close button") }
                pause(0.8)
            } else {
                problems.append("no price details row on the review step")
            }
            if case .fail(let m) = primaryInView("new-company-pay") { problems.append(m) }
            if !tapEnabled("new-company-pay", wait: 3) { problems.append("Found is not tappable") }
            guard has("founding-continue", wait: 8) else { return .fail("no founding-continue after founding: \(signature().text)") }
            guard tapID("founding-continue", wait: 2) else { return .fail("founding-continue is not tappable") }
            if bringIn({ $0.id.hasPrefix("home-company-") || $0.id == "company-tab-dashboard" }, wait: 6, search: true) == nil { problems.append("the founding moment did not land on a company: \(signature().text)") }
            return problems.isEmpty ? .pass() : .fail(problems.joined(separator: "; "))
        }
        step("new company: a trade that needs premises shows the premises picture cards") {
            guard openNewCompany() else { return .fail("could not open the trade table: " + tabState()) }
            guard tapID("trade-bakery", wait: 4, search: true) else { return .fail("no bakery trade") }
            guard tapEnabled("new-company-start", wait: 3) else { return .fail("bakery set-up not reached: " + tabState()) }
            app.leaveFoundingMap()
            guard has("new-company-review", wait: 4) else { return .fail("bakery set-up not reached: " + tabState()) }
            pause(2.0)
            app.swipeUp(velocity: .slow)
            pause(1.5)
            snap("founding-premises")
            return has("premises-0", wait: 2) || find(wait: 1, { $0.id.hasPrefix("premises-") }) != nil ? .pass() : .fail("no premises picture card")
        }
    }

    func testT24_OtherPopups() {
        step("store: the plans are behind the Plans door") {
            guard goTab("Store"), tapID("store-door-plans", wait: 4, search: true) else { return .fail("no Plans door") }
            guard has("plan-plus", wait: 4) || scrollToFind(limit: 30, { $0.id == "plan-plus" }) != nil else { return .fail("no plan-plus row on the Plans page") }
            return health("store plans")
        }
        step("luxury: an item opens its page and goes back to the showroom") {
            guard openPhoneApp("Luxury"), tapID("luxury-hero", wait: 2) else { return .skip("no showroom piece") }
            guard has("luxury-item-sheet", wait: 4), tapID("back-button", wait: 2) else { return .fail("the item page did not open or has no back button") }
            return has("luxury-hero", wait: 4) ? .pass() : .fail("back did not return to the showroom: \(signature().text)")
        }
        step("market: a listing shows the market price and a Buy button") {
            guard openPhoneApp("Marketplace"), tapPrefix("mk-listing-", wait: 5) else { return .skip("no listing in the Marketplace") }
            guard has("mk-prices", wait: 4) else { return .fail("the listing shows no market price: \(signature().text)") }
            guard has("mk-buy", wait: 3) || has("mk-player-talk", wait: 1) else { return .fail("the listing has neither Buy nor Talk: \(signature().text)") }
            return has(Self.backID, wait: 2) ? health("marketplace listing", clip: false) : .fail("the listing has no Back: \(signature().text)")
        }
        step("news: the business paper link opens and Back returns") {
            guard openPhoneApp("Inbox"), tapID("phone-tab-News", wait: 3), tapID("news-paper-link", wait: 4, search: true) else { return .skip("no paper link") }
            attachSettledScreen("inside-inbox-paper")
            let h: R = health("news paper")
            guard tapBack() else { return .fail("no Back on the paper") }
            return h
        }
        step("invest: the fund manager opens on Invest's background") {
            guard openPhoneApp("Invest"), tapID("market-tab-Invest", wait: 3), tapID("invest-fund-manager", wait: 4, search: true) else { return .skip("no fund manager card") }
            attachSettledScreen("inside-invest-fund-manager")
            return health("fund manager")
        }
        step("profile: the friends page opens on Profile's background") {
            guard openPhoneApp("Profile"), tapWhere(wait: 4, search: true, { (h: Hit) -> Bool in h.type == .button && h.label.hasPrefix("Friends") }) else { return .skip("no Friends row") }
            attachSettledScreen("inside-profile-friends")
            return health("friends")
        }
        step("weather: a country chip switches the forecast in place") {
            guard openPhoneApp("Inbox"), tapID("phone-tab-News", wait: 3), tapID("news-section-weather", wait: 3) else { return .skip("no Weather section on the News") }
            let chips: [String] = ids(prefix: "weather-city-", wait: 3)
            guard chips.count > 1 else { return .waiting("one country only, so no country chips") }
            guard tapID(chips[1]) else { return .fail("cannot tap \(chips[1])") }
            if popupUp(1) { return .fail("the chip opened a popup instead of switching in place") }
            return health("weather \(chips[1])")
        }
    }
}
