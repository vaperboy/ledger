import SwiftUI

struct StatesGallery: View {
    @State private var firstTime = "Seen"
    @State private var seed = 0

    private static let rows: [(n: Int, screen: String, drawing: MBIcon, title: String, action: String?)] = [
        (n: 1, screen: "Home: no company yet", drawing: .emptyHome, title: "Pick a trade, see the full start-up cost, then decide.", action: "Choose a trade"),
        (n: 2, screen: "Inbox", drawing: .emptyInbox, title: "No messages yet. Staff, customers and the bank write to you here.", action: nil),
        (n: 3, screen: "Bank statements", drawing: .emptyReports, title: "No week has closed yet. The first statement appears at the end of the first week.", action: nil),
        (n: 4, screen: "Season Pass: collection tab", drawing: .emptySeason, title: "Rewards you claim from the pass stand here.", action: nil),
        (n: 5, screen: "Cabinet", drawing: .emptyCabinet, title: "Pieces from boxes, the Season Pass and auctions stand here.", action: "Open the Store"),
        (n: 6, screen: "Company: Team", drawing: .emptyTeam, title: "No staff yet. Hire people to cover the work.", action: "Hire"),
        (n: 7, screen: "Company: hiring, applicants", drawing: .emptyApplicants, title: "Your search is out. Replies arrive over the next days.", action: nil),
        (n: 8, screen: "Company: volume contracts", drawing: .emptyContracts, title: "None yet. Offers from business customers arrive in the Inbox.", action: nil),
        (n: 9, screen: "Company: developments", drawing: .emptyProjects, title: "No development yet. Buy land, wait for zoning, build, then sell.", action: "Start a development"),
        (n: 10, screen: "Company: licences", drawing: .emptyLicences, title: "This business has no licences to add.", action: nil),
        (n: 11, screen: "Company: equipment", drawing: .emptyEquipment, title: "No equipment yet. Machines you buy in the Marketplace work here.", action: "Open TechPro"),
        (n: 12, screen: "Company: new-car showroom", drawing: .emptyShowroom, title: "The showroom is empty. Order cars and they arrive on the lot.", action: "Order cars"),
        (n: 13, screen: "Company: used-car yard", drawing: .emptyYard, title: "The yard is empty. Buy cars in Marketplace to sell them here.", action: "Buy cars in Marketplace"),
        (n: 14, screen: "Company: fish farm pens", drawing: .emptyPens, title: "No fish in the pens. Stock a pen and the fish grow week by week.", action: nil),
        (n: 15, screen: "Company page: company no longer exists", drawing: .emptyCompanyGone, title: "This company no longer exists.", action: "Back"),
        (n: 16, screen: "Company: Sales, no product", drawing: .emptyProducts, title: "Nothing on sale yet. Add a product or service to start taking money.", action: "Add a product"),
        (n: 17, screen: "Company: business customers", drawing: .emptyCustomers, title: "No business customers yet. Accounts open as your reputation grows.", action: nil),
        (n: 18, screen: "Group tab: one company", drawing: .emptyGroup, title: "One company so far. Found or buy another and it joins your group here.", action: "Add to group"),
        (n: 19, screen: "Boardroom", drawing: .emptyBoardroom, title: "Nobody runs it but you. A board forms when you sell shares.", action: nil),
        (n: 20, screen: "Chain: chain no longer exists", drawing: .emptyNetwork, title: "This chain no longer exists.", action: "Back to Group"),
        (n: 21, screen: "Franchises: no brand takes franchisees", drawing: .emptyFranchise, title: "No brand takes franchisees right now. New brands open their doors each season.", action: nil),
        (n: 22, screen: "Supply: nothing to supply", drawing: .emptySupply, title: "Nothing to supply yet. Add a product or service and its suppliers show here.", action: nil),
        (n: 23, screen: "Startups tab: you run no startup", drawing: .emptyStartups, title: "You run no startup. Put in seed money and other players can back it.", action: "Open a startup"),
        (n: 24, screen: "Startups: your startup shares", drawing: .emptyShares, title: "You hold no startup shares. Back one under Browse.", action: "Browse"),
        (n: 25, screen: "Joint venture: partners", drawing: .emptyPartners, title: "You own it alone. Invite a friend to take a share.", action: "Invite a friend"),
        (n: 26, screen: "Bank: statements", drawing: .emptyStatements, title: "No movements kept for this period.", action: nil),
        (n: 27, screen: "Bank: loans", drawing: .emptyLoans, title: "You owe nothing. Loans you take show here with what is left to pay.", action: nil),
        (n: 28, screen: "Activity", drawing: .emptyActivity, title: "Nothing has moved yet. Sales, wages and tax are listed as they happen.", action: nil),
        (n: 29, screen: "Desk", drawing: .emptyDesk, title: "Nothing on the desk today. Come back tomorrow.", action: nil),
        (n: 30, screen: "News", drawing: .emptyNews, title: "No news yet. Headlines appear as the weeks go by.", action: nil),
        (n: 31, screen: "Reviews", drawing: .emptyReviews, title: "No reviews yet. Customers write once they have bought.", action: nil),
        (n: 32, screen: "AirStay: your rentals", drawing: .emptyRentals, title: "None of your companies rents a place.", action: "Explore places"),
        (n: 33, screen: "TechPro: basket", drawing: .emptyBasket, title: "Your basket is empty.", action: "Go to the store"),
        (n: 34, screen: "Atlas: policies", drawing: .emptyPolicies, title: "Start a company to insure it.", action: nil),
        (n: 35, screen: "Luxury: vault", drawing: .emptyVault, title: "What you buy in the showroom is kept here.", action: "Open the showroom"),
        (n: 36, screen: "Marketplace: your listings", drawing: .emptyMarketplace, title: "Buy something here, or move a vehicle or machine in from a company.", action: nil),
        (n: 37, screen: "Auctions", drawing: .emptyAuctions, title: "No auctions are running right now. Check back soon.", action: nil),
        (n: 38, screen: "Market: Invest", drawing: .emptyPortfolio, title: "You hold no shares or funds yet. Pick one under Overview to invest.", action: nil),
        (n: 39, screen: "Market: Exchange orders", drawing: .emptyExchange, title: "No open orders. Leave one on a share; it settles at the day's close.", action: nil),
        (n: 40, screen: "Friends", drawing: .emptyFriends, title: "No friends yet. Add a friend by name to race and trade.", action: "Add a friend"),
    ]

    private static func key(_ icon: MBIcon) -> String {
        let name = icon.rawValue.dropFirst("empty".count)
        return name.prefix(1).lowercased() + name.dropFirst()
    }

    var body: some View {
        MBScroll {
            MBSegmented(selection: $firstTime, items: ["Seen", "First time"], title: { $0 }, style: .range, label: "States")
            VStack(spacing: MB.Space.gutter) {
                ForEach(Self.rows, id: \.n) { row in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text("\(row.n). \(row.screen)").mbText(.micro)
                        MBEmptyState(drawing: row.drawing, title: row.title, actionTitle: row.action, action: row.action == nil ? nil : {})
                    }
                    .padding(MB.Space.l)
                    .mbCard(lift: .flat)
                    .accessibilityIdentifier("states-empty-\(Self.key(row.drawing))")
                }
                MBEmptyState.nothingYet(title: "Nothing here yet.").mbCard(lift: .flat)
                MBEmptyState.nothingFound(title: "No match.").mbCard(lift: .flat)
                MBEmptyState.error(retry: {}).mbCard(lift: .flat)
                MBSkeletonCard(kind: .hero)
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .wide)
                MBSkeletonCard(kind: .strip)
                MBSkeletonCard(kind: .fit)
                MBLockedCard(title: "Startups", requirement: "Unlocks at level 12.", progress: 0.75, progressText: "Level 9 of 12")
            }
            .id(seed)
        }
        .accessibilityIdentifier("states-gallery")
        .onChange(of: firstTime) { _, value in
            guard value == "First time" else { return }
            MBEmptySeen.reset()
            seed += 1
        }
        .mbScreen(title: "States", subtitle: "Empty, loading, locked")
    }
}
