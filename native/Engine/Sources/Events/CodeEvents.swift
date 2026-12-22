import Foundation
import GameCore

enum CodeEvents {
    static func entry(_ id: String, _ title: String, days: Int, _ ignore: IgnoreOutcome, serious: Bool = false, tone: String = "n") -> EventDefinition {
        EventDefinition(id: id, source: .code, title: title, tone: tone, severity: serious ? .serious : .normal, ignoreOutcome: ignore, expiryDays: days)
    }

    static let definitions: [EventDefinition] = [
        entry("contractlate", "A contract payment is late", days: 14, .lapse("Nobody answered, so it stays frozen and the late fees go on."), serious: true, tone: "bad"),
        entry("sue16", "A customer is suing a business", days: 21, .lapse("Nobody answered the lawsuit, so the court rules for the customer by default."), serious: true, tone: "bad"),
        entry("cy56r", "Ransomware has locked the systems", days: 7, .choice(1, "Nobody answered, so the systems were rebuilt without paying the attackers."), serious: true, tone: "bad"),
        entry("cy56l", "Customer data has leaked", days: 7, .choice(1, "Nobody answered, so the leak was kept quiet and nobody was told."), serious: true, tone: "bad"),
        entry("pay29s", "Payroll is short", days: 7, .lapse("Nobody put money in, so the wages stay unpaid."), serious: true, tone: "bad"),
        entry("taxdue", "Tax bill is more than your accounts hold", days: 28, .lapse("Nobody chose how to pay, so the bill stays open and the tax office keeps counting."), serious: true, tone: "bad"),
        entry("emg37", "The manager asks what to do about an emergency", days: 14, .choice(-1, "Nobody answered, so the manager waited and watched."), tone: "bad"),
        entry("emg37.cash", "Cash is running out", days: 14, .choice(-1, "Nobody answered, so the manager waited and watched while the cash ran down."), serious: true, tone: "bad"),
        entry("emg37.loss", "Three months of losses", days: 14, .choice(-1, "Nobody answered, so the losses were given three more months."), serious: true, tone: "bad"),
        entry("own27", "A shareholder asks for a decision", days: 21, .handler("shareholders", "Nobody answered, so the shareholders took your silence as a refusal."), tone: "bad"),
        entry("own27.divq", "Dividend for the quarter", days: 28, .handler("shareholders", "Nobody answered, so no dividend was paid this quarter.")),
        entry("own27.rofr", "A shareholder wants to sell its stake", days: 21, .handler("shareholders", "Nobody answered, so the shareholder sold to the outside buyer.")),
        entry("mgrraise", "A manager asks for a raise", days: 21, .choice(2, "Nobody answered, so the raise was refused and they feel turned down.")),
        entry("staffx", "Staff ask for a decision", days: 21, .choice(-1, "Nobody answered, so the request was turned down and morale suffers.")),
        entry("mgrpoach", "A rival wants to hire your manager", days: 14, .choice(1, "Nobody answered, so the rival's offer was left unmatched and the manager may go."), tone: "bad"),
        entry("mgrsucc", "The manager is leaving", days: 28, .choice(-1, "Nobody answered, so no successor was hired before the manager left."), tone: "bad"),
        entry("mprop", "A manager proposes a plan", days: 14, .choice(2, "Nobody answered, so the proposal was put off.")),
        entry("prop", "A manager proposes a purchase or a change", days: 21, .choice(-1, "Nobody answered, so the proposal was turned down.")),
        entry("tg58talk", "A talk about targets", days: 28, .lapse("Nobody answered, so targets stay as they were.")),
        entry("tg58bad", "Three bad months at a business", days: 28, .choice(0, "Nobody answered, so the manager got one more chance."), tone: "bad"),
        entry("tg58bud", "Budgets to approve", days: 28, .lapse("Nobody answered, so last year's budgets stay in force.")),
        entry("cpx56", "A manager asks about a complex request", days: 14, .lapse("Nobody answered, so nothing was done.")),
        entry("asst", "Hire an assistant manager?", days: 21, .choice(1, "Nobody answered, so the hire did not go ahead.")),
        entry("ftx", "A fixed term ends", days: 28, .choice(-1, "Nobody answered, so the contract ended on its date.")),
        entry("wfoc", "Weekly plan", days: 7, .lapse("Nobody chose a plan, so the week ran as before.")),
        entry("dord", "A daily order", days: 7, .choice(-1, "Nobody answered, so the order lapsed.")),
        entry("dmove", "A move for the day", days: 7, .lapse("Nobody answered, so the moment passed.")),
        entry("prmr", "A worker asks about your promise", days: 14, .choice(-1, "Nobody answered, so the promise slipped and the worker lost some trust."), tone: "bad"),
        entry("st28ann", "A work anniversary", days: 14, .lapse("Nobody marked the anniversary, and the team noticed.")),
        entry("st28ret", "A worker is retiring", days: 14, .lapse("Nobody said goodbye, and the team noticed.")),
        entry("st28life", "Good news from a worker", days: 14, .lapse("Nobody replied to the news.")),
        entry("st28pro", "Promote a worker?", days: 21, .choice(-1, "Nobody answered, so the promotion did not happen.")),
        entry("oil24", "A resource discovery", days: 28, .lapse("Nobody answered, so the discovery licence lapsed.")),
        entry("club24", "A club bids for a player", days: 14, .choice(-1, "Nobody answered, so the player stayed and the bid lapsed.")),
        entry("fr24", "A franchisee is in trouble", days: 21, .choice(0, "Nobody answered, so the franchisee was given more time."), tone: "bad"),
        entry("fb24", "The franchisor demands an answer", days: 21, .choice(-1, "Nobody answered, so the franchise contract ended."), serious: true, tone: "bad"),
        entry("pr28int", "A reporter wants an interview", days: 14, .lapse("Nobody answered, so the paper ran the story without your comment.")),
        entry("ucoffer", "An offer for a used car", days: 14, .lapse("Nobody answered, so the offer lapsed.")),
        entry("wx56prep", "A storm is coming", days: 7, .choice(-1, "Nobody answered, so nothing was secured before the storm."), tone: "bad"),
        entry("pvo", "A private deal is offered", days: 14, .choice(-1, "Nobody answered, so the offer was withdrawn.")),
        entry("fav31", "A favour is asked", days: 14, .choice(-1, "Nobody answered, so the favour was not done and they noticed.")),
        entry("ctv", "A volume contract is offered", days: 14, .lapse("Nobody answered, so the offer lapsed.")),
        entry("acct", "A key account asks for an answer", days: 14, .lapse("Nobody answered, so the account was left waiting.")),
        entry("inbox.question", "A question without a definition", days: 14, .lapse("Nobody answered, so nothing was done.")),
    ]
}
