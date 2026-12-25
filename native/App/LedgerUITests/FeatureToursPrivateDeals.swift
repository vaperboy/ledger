import XCTest

extension FeatureToursTests {

    func testT42_PrivateOrders() {
        step("home: a private order does not show on Home, it waits in the Inbox") {
            guard goTab("Home") else { return .fail("no Home") }
            pause(1.5)
            attachSettledScreen("private-order-home")
            return find(wait: 1, { $0.id == "decision-panel" || $0.id == "home-decision-question" }) == nil ? .pass() : .fail("a decision card is on Home: \(signature().text)")
        }
        step("inbox: the private order shows its three answers") {
            guard openPhoneApp("Inbox"), inboxSegment("Needs you") else { return .fail("Inbox not reachable") }
            guard bringIn({ $0.label.contains("wedding cake order") }, wait: 4, search: true) != nil else { return .fail("the private order is not in Needs you: \(signature().text)") }
            guard bringIn({ $0.id == "inbox-question-facts" && $0.label.contains("deliver week") }, wait: 3, search: true) != nil else { return .fail("the card shows no facts line: \(signature().text)") }
            attachSettledScreen("private-order-inbox")
            guard openInboxQuestion() else { return .fail("Answer does not open the answer page: \(signature().text)") }
            for label in ["Accept", "Ask for more", "Decline"] where bringIn({ $0.id.hasPrefix("home-decision-option-") && $0.label.hasPrefix("Choose " + label) }, wait: 2, search: true) == nil {
                return .fail("no \(label) answer on the private order")
            }
            return .pass()
        }
        step("inbox: asking for more brings a counter-offer card") {
            guard let opt = bringIn({ $0.id.hasPrefix("home-decision-option-") && $0.label.hasPrefix("Choose Ask for more") }, wait: 3, search: true) else { return .fail("no Ask for more answer") }
            touch(opt)
            if has("home-decision-confirm", wait: 1.5) { tapID("home-decision-confirm") }
            if has("decision-next", wait: 2) { tapID("decision-next") }
            pause(1.0)
            _ = inboxSegment("Needs you")
            guard bringIn({ $0.label.contains("counters at 7% more") }, wait: 4, search: true) != nil else { return .fail("no counter-offer after asking for more: \(signature().text)") }
            guard bringIn({ $0.id == "inbox-question-facts" && $0.label.contains("instead of") }, wait: 3, search: true) != nil else { return .fail("the counter card shows no money line") }
            attachSettledScreen("private-order-counter")
            return .pass()
        }
        step("inbox: accepting the counter answers it and the card goes") {
            guard let before = inboxWithDecision(), inboxSegment("Needs you"), openInboxQuestion() else { return .fail("no decision waiting") }
            guard let opt = bringIn({ $0.id.hasPrefix("home-decision-option-") && $0.label.hasPrefix("Choose Accept") }, wait: 3, search: true) else { return .fail("no Accept on the counter") }
            touch(opt)
            if has("home-decision-confirm", wait: 1.5) { tapID("home-decision-confirm") }
            if has("decision-next", wait: 2) { tapID("decision-next") }
            pause(1.0)
            attachSettledScreen("private-order-accepted")
            let after: Int = waitingNumber() ?? 0
            return after < before ? .pass("waiting \(before) -> \(after)") : .fail("waiting count \(before) -> \(after)")
        }
    }
}
