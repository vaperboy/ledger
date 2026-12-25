import SwiftUI
import GameCore
import Property
import Simulation

struct DayReportNext: View {
    let promise: NextDayPromise?

    var body: some View {
        let real: String? = ServerDeadlines.line(Self.deadlines(), now: OnlineLink.shared.serverNow.timeIntervalSince1970)
        if promise != nil || real != nil {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if let promise {
                    GameDaysLabel(Self.line(promise), role: .name, color: MB.ink, identifier: "day-report-next-day")
                }
                if let real {
                    RealTimeLabel(real, role: .name, color: MB.ink, identifier: "day-report-next-real")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
        }
    }

    static func line(_ promise: NextDayPromise) -> String { "Next day: " + promise.text }

    @MainActor static func deadlines() -> [ServerDeadline] {
        auctions() + cityServices() + contests() + goals()
    }

    @MainActor private static func auctions() -> [ServerDeadline] {
        guard let held = StoreSession.shared.auctions else { return [] }
        let me: String = GoldVault.meID
        return held.auctions.filter { (a: Auction) -> Bool in
            a.status == .live && (a.seller == me || a.leader == me || a.bids.contains { (b: AuctionBid) -> Bool in b.bidder == me })
        }.map { (a: Auction) -> ServerDeadline in
            ServerDeadline(at: a.endsAt, text: "bidding closes on \(AuctionLook.title(a.item))", readAt: held.now)
        }
    }

    @MainActor private static func cityServices() -> [ServerDeadline] {
        let model = CityServicesModel.shared
        guard let inbox = model.inbox, let read = model.readAt?.timeIntervalSince1970 else { return [] }
        let jobs: [ServerDeadline] = inbox.jobs.map { (job: CityServiceJob) -> ServerDeadline in
            ServerDeadline(at: job.expiresAt, text: "the job on \(CityServiceText.street(job.address)) runs out", readAt: read)
        }
        let offers: [ServerDeadline] = inbox.toAnswer.filter { $0.status == "open" }.map { (offer: CityServiceOffer) -> ServerDeadline in
            ServerDeadline(at: offer.expiresAt, text: "the offer from \(offer.fromName ?? "a business") runs out", readAt: read)
        }
        return jobs + offers
    }

    @MainActor private static func contests() -> [ServerDeadline] {
        let shared = CityNeighbours.shared
        guard let read = shared.contestsReadAt?.timeIntervalSince1970 else { return [] }
        return shared.contests.compactMap { (c: CityRivalry) -> ServerDeadline? in
            if c.status == .running, let ends = c.endsAt { return ServerDeadline(at: ends, text: "your guest contest ends", readAt: read) }
            return nil
        }
    }

    @MainActor private static func goals() -> [ServerDeadline] {
        let now: Date = OnlineLink.shared.serverNow
        guard let midnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime),
              midnight.timeIntervalSince(now) <= 6 * 3_600 else { return [] }
        return [ServerDeadline(at: midnight.timeIntervalSince1970, text: "your daily goals change", readAt: now.timeIntervalSince1970)]
    }
}
