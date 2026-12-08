import SwiftUI

extension PhoneApp {
    var helpText: String? {
        switch self {
        case .bank: return "Your bank holds your one account and your loans. Every company you own pays and earns through it. Check the balance, read statements and borrow when a company needs to grow."
        case .market: return "Invest shows your customers and the wider economy, and the Exchange trades every stock, raw material and public company. Look here before you set prices or spend on a new idea."
        case .inbox: return "The Inbox holds every decision, offer and warning waiting for you. Answer here: the day cannot move on while a question is open. The News tab covers the world, other players, government and weather."
        case .rankings: return "Rankings shows the leaderboards and the Hall of Fame. The Reviews tab shows what customers say about your companies."
        case .atlas: return "Atlas sells insurance for your companies. A policy costs a little each week and pays out when something goes wrong."
        case .techPro: return "TechPro sells software, equipment and vehicles. Buy what makes a company faster or cheaper to run."
        case .airStay: return "AirStay lists offices, shops and storage to rent. Pick the place a company works from and see the rent before you commit."
        case .profile: return "Your name, look, level and trophies. The Records tab shows your best weeks, your companies and where the money went."
        case .admin: return "Prices, limits, grants, bots and the world government. Every change is logged with your name."
        case .startups: return "Startups opens the Startups tab: found a startup other players can back, and back theirs."
        case .luxury: return "Luxury is where wealth is spent: cars, watches, art, yachts, jets and homes. Nothing here helps a company, but it shows how far you have come."
        case .marketplace: return "The Marketplace sells used items from private sellers. Make an offer and haggle: the price is rarely the last word. The Auctions tab is where artifacts and cards are bought and sold for cash."
        default: return nil
        }
    }
}
