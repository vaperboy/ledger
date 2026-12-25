import Foundation
import Simulation

struct CoachNames: Equatable {
    var home: String
    var phone: String
    var bank: String
    var insurance: String
    var goals: String
    var tax: String
    var homeTab: String
    var phoneTab: String
    var phoneOpen: Bool = true
}

struct CoachScript: Equatable {
    var names: CoachNames

    static let later = "Later"
    static let gotIt = "Got it"
    static let finish = "Done"

    var routeWords: CoachRouteWords {
        CoachRouteWords(back: "Tap Back.", home: "Tap \(names.home) at the bottom.", close: "Tap the X to close this.",
                        scrollUp: "Scroll up.", scrollDown: "Scroll down.", stuck: "Nothing to tap here. Tap Later to go on.",
                        later: Self.later, homeStop: .tabItem(names.homeTab))
    }

    var intro: [CoachMark] {
        [CoachMark(stop: .founderFace, text: "Pick how you look, then tap Next.", patient: true),
         CoachMark(stop: .founderName, text: "Type your name, then tap Next.", patient: true),
         CoachMark(stop: .founderCountry, text: "Tap your country, then tap Start.", patient: true)]
    }

    private var openShop: CoachMark { CoachMark(stop: .homeCompany, text: "Tap your business to open it.") }

    private func inCompany(_ tile: CoachStop, _ text: String) -> [CoachMark] {
        [CoachMark(stop: tile, text: text),
         CoachMark(stop: .manageGrid, text: "Scroll down to find it."),
         CoachMark(stop: .companyBar, text: "Tap Manage at the top."),
         openShop]
    }

    private var phoneWay: [CoachMark] {
        names.phoneOpen ? [CoachMark(stop: .tabItem(names.phoneTab), text: "Tap \(names.phone) at the bottom.")] : []
    }

    private var bankWay: [CoachMark] {
        [CoachMark(stop: .phoneApp(names.bank), text: "Tap \(names.bank)."),
         CoachMark(stop: .homeBank, text: "Tap \(names.bank) to see your money.")] + phoneWay
    }

    private var founding: [CoachMark] {
        [CoachMark(stop: .tradeOpen, text: "Now tap the button to go on."),
         CoachMark(stop: .tradeList, text: "Tap the business you want to run."),
         CoachMark(stop: .startBusiness, text: "Tap here to start your first business.")]
    }

    func marks(_ step: TutorialStep) -> [CoachMark] {
        switch step {
        case .chooseTrade:
            return [CoachMark(stop: .foundContinue, text: "Tap Open my own to take this business.")] + founding
        case .setUpCompany:
            return [CoachMark(stop: .foundReview, text: "Set it up, then go on at the bottom."),
                    CoachMark(stop: .foundContinue, text: "Tap Open my own to take this business.")] + founding
        case .signCompany:
            return [CoachMark(stop: .foundPay, text: "Sign your name, then tap Found."),
                    CoachMark(stop: .foundReview, text: "Go on at the bottom to see the price."),
                    CoachMark(stop: .foundContinue, text: "Tap Open my own to take this business.")] + founding
        case .setPrice:
            return [CoachMark(stop: .itemPrice, text: "Pick a price, then tap Done.", inSheet: true),
                    CoachMark(stop: .firstItemRow, text: "Tap what you sell to set its price.")]
                + inCompany(.managePrices, "Tap your prices.")
        case .nextDay:
            return [CoachMark(stop: .nextDay, text: "Tap Next day and see who buys.")]
        case .customers:
            return [CoachMark(stop: .customersPage, text: "Customers are the people who buy from you.", ack: Self.gotIt)]
                + inCompany(.manageCustomers, "Tap Customers to see who buys.")
        case .suppliers:
            return [CoachMark(stop: .supplierList, text: "Suppliers send you the things you sell.", ack: Self.gotIt),
                    CoachMark(stop: .manageSuppliers, text: "Tap Suppliers to see who sends your stock.")]
                + inCompany(.manageStock, "Tap Stock: the things you have to sell.")
        case .hire:
            return [CoachMark(stop: .hireTalk, text: "Make an offer they like.", patient: true),
                    CoachMark(stop: .hireApplicant, text: "Tap a person to offer them work.", ack: Self.later),
                    CoachMark(stop: .hireActions, text: "Look for people with this button.", ack: Self.later),
                    CoachMark(stop: .teamHire, text: "Tap Hire to find a helper.", ack: Self.later)]
                + inCompany(.manageTeam, "Tap Team to hire a helper.")
        case .team:
            return [CoachMark(stop: .teamWall, text: "These are your people and what they earn.", ack: Self.gotIt)]
                + inCompany(.manageTeam, "Tap Team to see your people.")
        case .money:
            return [CoachMark(stop: .results, text: "Money in and out. Profit: money you keep.", ack: Self.gotIt),
                    CoachMark(stop: .companyBar, text: "Tap Results to see your money."),
                    openShop]
        case .phone:
            return [CoachMark(stop: .phoneHome, text: "Your \(names.phone) holds your apps, like a real one.", ack: Self.gotIt)] + phoneWay
        case .bank:
            return [CoachMark(stop: .bankAccount, text: "This is your \(names.bank). Your money lives here.", ack: Self.gotIt)] + bankWay
        case .tax:
            return [CoachMark(stop: .bankTax, text: "\(names.tax): money you pay the country. Pay here.", ack: Self.gotIt),
                    CoachMark(stop: .bankTaxTab, text: "Tap Pay \(names.tax.lowercased()).")] + bankWay
        case .insurance:
            return [CoachMark(stop: .insuranceHome, text: "\(names.insurance) pays you back when something bad happens.", ack: Self.gotIt),
                    CoachMark(stop: .phoneApp(names.insurance), text: "Tap \(names.insurance).")] + phoneWay
        case .goal:
            return [CoachMark(stop: .goalsPage, text: "\(names.goals) give you prizes. Pick one to try.", ack: Self.gotIt),
                    CoachMark(stop: .homeGoals, text: "Tap \(names.goals) to see your prizes.")]
        case .finish:
            return [CoachMark(stop: .nextDay, text: "Now sell, earn and hire. Tap Next day.", ack: Self.finish)]
        }
    }

    func done(_ step: TutorialStep, hired: Bool = false) -> String {
        switch step {
        case .chooseTrade: return "Great choice! You have a business to build."
        case .setUpCompany: return "Nice place! One last check."
        case .signCompany: return "You did it! Your business is open."
        case .setPrice: return "Price set! People can buy from you now."
        case .nextDay: return "First day done! You saw your day."
        case .customers: return "Now you know who you sell to."
        case .suppliers: return "Good! You know where your stock comes from."
        case .hire: return hired ? "Welcome your new helper!" : "Okay, you can hire later."
        case .team: return "Now you know who earns what."
        case .money: return "You can read your money now."
        case .phone: return "Nice, you found your \(names.phone)."
        case .bank: return "You found your money."
        case .tax: return "\(names.tax) sorted. No surprises."
        case .insurance: return "Good, your business can stay safe."
        case .goal: return "You have something to aim for."
        case .finish: return "You did it! Now run your business."
        }
    }
}
