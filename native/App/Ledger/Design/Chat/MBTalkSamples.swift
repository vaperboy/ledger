import Foundation

enum MBTalkSamples {
    private static let maria = MBTalkParty(name: "Maria Lopez", role: "Shop manager")
    private static let candidate = MBTalkParty(name: "Daniel Okoye", role: "Candidate, Sales lead")
    private static let boardParty = MBTalkParty(name: "Board of Directors", role: "Board room", icon: .group)
    private static let seller = MBTalkParty(name: "Priya Shah", role: "Marketplace seller")

    private static func line(_ id: String, _ party: MBTalkParty, _ text: String) -> MBChatMessage {
        MBChatMessage(id: id, kind: .theirs, sender: party, text: text)
    }

    static let decision = MBTalk(
        id: "sample.decision", kind: .decision, party: maria, title: "Repair the shop freezer", status: .needsAnswer,
        messages: [
            line("d1", maria, "The freezer broke down this morning."),
            line("d2", maria, "A repair is £400. Replacing it is £2,100, and we keep losing stock until it is fixed."),
        ],
        options: [
            MBChatOption(id: "0", title: "Decline", consequence: "Stock keeps spoiling", role: .refusal),
            MBChatOption(id: "1", title: "Repair it", consequence: "Costs £400", role: .positive, cost: 400),
            MBChatOption(id: "2", title: "Replace it", consequence: "Costs £2,100", role: .neutral, cost: 2_100, holds: true),
        ])

    static let hiring = MBTalk(
        id: "sample.hiring", kind: .hiring, party: candidate, title: "Hire a sales lead", status: .needsAnswer,
        messages: [
            line("h1", candidate, "Thanks for meeting me. Here is how I rate myself."),
            MBChatMessage(id: "h2", kind: .figures, figures: [
                MBChatFigure(label: "Sales", value: 82),
                MBChatFigure(label: "Service", value: 64),
                MBChatFigure(label: "Speed", value: 71),
            ]),
            line("h3", candidate, "I am asking for £52,000 a year."),
            MBChatMessage(id: "h4", kind: .payTrack, payTrack: MBPayTrackModel(
                theirAsk: 52_000, yourOffer: 46_000, range: 40_000...60_000,
                marks: [MBPayTrackModel.Mark(label: "Market", value: 48_000)], currency: "£", gapUnit: "a year")),
        ],
        options: [
            MBChatOption(id: "0", title: "Hold firm", consequence: "He may walk away", role: .refusal),
            MBChatOption(id: "1", title: "Meet in the middle", consequence: "£49,000 a year", role: .positive),
        ])

    static let board = MBTalk(
        id: "sample.board", kind: .board, party: boardParty, title: "Open a second site", status: .resolved,
        messages: [
            line("b1", boardParty, "We are asked to approve a second site in Leeds."),
            MBChatMessage(id: "b2", kind: .vote, vote: MBChatVote(
                seats: [
                    MBChatVote.Seat(name: "Alice Grant", yes: true),
                    MBChatVote.Seat(name: "Ben Hall", yes: true),
                    MBChatVote.Seat(name: "Carla Diaz", yes: false),
                    MBChatVote.Seat(name: "Dev Patel", yes: true),
                    MBChatVote.Seat(name: "Erin Walsh", yes: true),
                ], yesShare: 0.8, needed: 0.5, result: .carried)),
            MBChatMessage(id: "b3", kind: .system, text: "Motion carried"),
        ])

    static let haggle = MBTalk(
        id: "sample.haggle", kind: .haggle, party: seller, title: "Vintage espresso machine", status: .waiting,
        messages: [
            line("g1", seller, "Hi, thanks for your interest."),
            line("g2", seller, "I can do it for a fair price."),
            MBChatMessage(id: "g3", kind: .offer, offer: MBChatOffer(
                kindLine: "Offer from Priya Shah", amount: 1_800, symbol: "£",
                details: [MBChatOffer.Detail(label: "Item", value: "Espresso machine"), MBChatOffer.Detail(label: "Delivery", value: "Free")])),
        ], allowsFreeText: true)

    static let resolved = MBTalk(
        id: "sample.resolved", kind: .decision, party: maria, title: "Repair the shop freezer", status: .resolved,
        messages: [
            line("r1", maria, "The freezer broke down this morning."),
            MBChatMessage(id: "r2", kind: .yours, text: "Repair it"),
            line("r3", maria, "Done. It is running again."),
            MBChatMessage(id: "r4", kind: .system, text: "You chose Repair it"),
        ])

    static func advance(_ talk: MBTalk, with option: MBChatOption) -> MBTalkStep {
        let reply = MBChatMessage(id: "\(talk.id).reply", kind: .theirs, sender: talk.party, text: "Understood. I will take care of it.")
        let close = MBChatMessage(id: "\(talk.id).closed", kind: .system, text: "You chose \(option.title)")
        return MBTalkStep(messages: [reply, close], options: [], status: .resolved)
    }
}
