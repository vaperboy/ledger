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
    var map: String = "Map"
    var mapTab: String = "build"
}

struct CoachScript: Equatable {
    var names: CoachNames

    static let later = "Later"
    static let gotIt = "Got it"
    static let finish = "Done"

    var routeWords: CoachRouteWords {
        CoachRouteWords(back: "Go back. Tap the arrow at the top.", home: "Tap \(names.home) at the bottom.", close: "Tap the X to close this.",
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
        [CoachMark(stop: .registeredSetUp, text: "Tap here to set up your company."),
         CoachMark(stop: .foundPay, text: "Now tap Pay and register!"),
         CoachMark(stop: .foundSign, text: "Sign your name here with your finger."),
         CoachMark(stop: .foundName, text: "Give it a name, then tap Write the papers."),
         CoachMark(stop: .tradeOpen, text: "Now tap Choose."),
         CoachMark(stop: .tradeList, text: "Tap the business you want to run."),
         CoachMark(stop: .startBusiness, text: "Tap here to start your first business.")]
    }

    private var renting: [CoachMark] {
        [CoachMark(stop: .dealSign, text: "Tap this button to sign the deal."),
         CoachMark(stop: .foundSign, text: "Sign your name here with your finger."),
         CoachMark(stop: .dealNext, text: "Read the deal, then tap this button."),
         CoachMark(stop: .mapChoose, text: "Now tap Choose this place.")]
    }

    func marks(_ step: TutorialStep) -> [CoachMark] {
        switch step {
        case .chooseTrade, .setUpCompany, .signCompany:
            return founding
        case .findPlace:
            return renting + [CoachMark(stop: .setUpPlace, text: "First, tap Find a place."),
                              CoachMark(stop: .takeLoan, text: "Short of money? The bank can lend it.", ack: Self.later), openShop]
        case .buyGear:
            return [CoachMark(stop: .setUpGear, text: "Now buy the equipment."), openShop]
        case .orderGoods:
            return [CoachMark(stop: .openingOrder, text: "Order your first goods."),
                    CoachMark(stop: .setUpGoods, text: "Tap Order goods."), openShop]
        case .openDoors:
            return [CoachMark(stop: .openDoors, text: "All ready. Tap Open the doors!"), openShop]
        case .pickProduct:
            return [CoachMark(stop: .firstItemRow, text: "Turn on one thing to sell."),
                    CoachMark(stop: .setUpSell, text: "Tap Choose what to sell.")]
                + inCompany(.managePrices, "Tap what you sell.")
        case .setPrice:
            return [CoachMark(stop: .itemPrice, text: "Pick a price, then tap Use this price.", inSheet: true),
                    CoachMark(stop: .firstItemRow, text: "Tap what you sell to pick its price.")]
                + inCompany(.managePrices, "Tap your prices.")
        case .nextDay:
            return [CoachMark(stop: .nextDay, text: "Tap Next day and see who buys.")]
        case .marketing:
            return [CoachMark(stop: .marketingChoose, text: "Go with this one, if you like it.", ack: Self.later),
                    CoachMark(stop: .marketingAsk, text: "Read your wish, then tap Ask agencies for ideas.", ack: Self.later),
                    CoachMark(stop: .marketingRunning, text: "People are hearing about your shop now.", ack: Self.gotIt)]
                + inCompany(.manageMarketing, "Tell people about your shop. Tap Marketing.")
        case .customers:
            return [CoachMark(stop: .customersPage, text: "Customers are the people who buy from you.", ack: Self.gotIt)]
                + [CoachMark(stop: .phoneApp("Reviews"), text: "Tap Reviews to see who buys.")] + phoneWay
        case .suppliers:
            return [CoachMark(stop: .supplierList, text: "Suppliers send you the things you sell.", ack: Self.gotIt),
                    CoachMark(stop: .manageSuppliers, text: "Tap Stock to see who sends your things.")]
                + inCompany(.manageStock, "Tap Stock: the things you have to sell.")
        case .hire:
            return [CoachMark(stop: .hireTalk, text: "Tap an offer they will like.", patient: true),
                    CoachMark(stop: .hireApplicant, text: "Tap Talk to meet this person.", ack: Self.later),
                    CoachMark(stop: .hireRole, text: "Tap the kind of worker you need.", ack: Self.later),
                    CoachMark(stop: .hireActions, text: "Tap this button to find people.", ack: Self.later),
                    CoachMark(stop: .hireWait, text: "People answer in a few days.", ack: Self.later),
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
        case .map:
            return [CoachMark(stop: .mapActions, text: "Here you rent or buy places in town.", ack: Self.gotIt),
                    CoachMark(stop: .tabItem(names.mapTab), text: "Tap \(names.map) at the bottom.")]
        case .finish:
            return [CoachMark(stop: .nextDay, text: "Now sell, earn and hire. Tap Next day.", ack: Self.finish)]
        }
    }

    func done(_ step: TutorialStep, hired: Bool = false) -> String {
        switch step {
        case .chooseTrade: return "Great choice! You have a business to build."
        case .setUpCompany: return "Good name! Now the papers."
        case .signCompany: return "You did it! The company is yours."
        case .findPlace: return "You have a place!"
        case .buyGear: return "Your equipment is in."
        case .orderGoods: return "Goods are on the way."
        case .openDoors: return "The doors are open!"
        case .pickProduct: return "Good pick! Now you have something to sell."
        case .setPrice: return "Price set! People can buy from you now."
        case .nextDay: return "First day done! You saw your day."
        case .marketing: return "Now you know how to tell people."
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
        case .map: return "Now you know where to find places."
        case .finish: return "You did it! Now run your business."
        }
    }
}
