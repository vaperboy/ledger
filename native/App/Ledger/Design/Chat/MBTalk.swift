import Foundation

enum MBTalkKind: String, Codable, CaseIterable {
    case decision, hiring, pay, review, board, tender, supplier, franchise, buyer, jointVenture, advisor, haggle, friend, deal

    var channel: String {
        switch self {
        case .decision, .advisor, .review: return "SECURE CHAT"
        case .hiring, .pay, .tender, .supplier, .franchise, .buyer, .deal: return "NEGOTIATION"
        case .board, .jointVenture: return "BOARD ROOM"
        case .friend, .haggle: return "PRIVATE MESSAGE"
        }
    }

    var isTrade: Bool {
        switch self {
        case .haggle, .deal, .buyer, .supplier, .franchise, .friend: return true
        default: return false
        }
    }

    var icon: MBIcon {
        switch self {
        case .decision, .advisor: return .question
        case .hiring: return .personPlus
        case .pay: return .coin
        case .review: return .stats
        case .board, .jointVenture: return .group
        case .tender, .deal: return .signature
        case .supplier: return .truck
        case .franchise: return .storefront
        case .buyer: return .building
        case .haggle: return .tag
        case .friend: return .gift
        }
    }
}

struct MBTalkPlayer: Equatable, Codable {
    var colour: Int
    var seed: String
    var look: String? = nil
}

struct MBTalkParty: Equatable, Codable {
    var name: String
    var role: String
    var face: MBArtKey? = nil
    var crest: MBArtKey? = nil
    var icon: MBIcon? = nil
    var mood: Double? = nil
    var player: MBTalkPlayer? = nil

    var initial: String { name.first.map { String($0).uppercased() } ?? "" }

    enum CodingKeys: String, CodingKey { case name, role, face, crest, icon, mood, player }
}

enum MBTalkStatus: String, Codable { case needsAnswer, waiting, resolved, closed }

struct MBChatOption: Identifiable, Equatable, Codable {
    enum Role: String, Codable { case positive, refusal, postpone, neutral }

    var id: String
    var title: String
    var consequence: String = ""
    var role: Role = .neutral
    var cost: Double? = nil
    var holds: Bool = false
    var blockedReason: String? = nil
    var identifier: String? = nil
}

struct MBTalkStep: Equatable {
    var messages: [MBChatMessage]
    var options: [MBChatOption]
    var status: MBTalkStatus
    var mood: Double? = nil
    var terms: [TalkTerm]? = nil
    var patience: TalkPatience? = nil
    var sendTitle: String? = nil
    var sendBlockedReason: String? = nil
}

struct MBTalk: Identifiable, Equatable, Codable {
    var id: String
    var kind: MBTalkKind
    var party: MBTalkParty
    var title: String
    var status: MBTalkStatus
    var messages: [MBChatMessage]
    var options: [MBChatOption] = []
    var allowsFreeText: Bool = false
    var expiry: Date? = nil
    var messageID: Int? = nil
    var route: NavRoute? = nil

    enum CodingKeys: String, CodingKey {
        case id, kind, party, title, status, messages, options, allowsFreeText, expiry, messageID, route
    }

    init(id: String, kind: MBTalkKind, party: MBTalkParty, title: String, status: MBTalkStatus, messages: [MBChatMessage],
         options: [MBChatOption] = [], allowsFreeText: Bool = false, expiry: Date? = nil, messageID: Int? = nil, route: NavRoute? = nil) {
        self.id = id
        self.kind = kind
        self.party = party
        self.title = title
        self.status = status
        self.messages = messages
        self.options = options
        self.allowsFreeText = allowsFreeText
        self.expiry = expiry
        self.messageID = messageID
        self.route = route
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(MBTalkKind.self, forKey: .kind)
        party = try c.decode(MBTalkParty.self, forKey: .party)
        title = try c.decode(String.self, forKey: .title)
        status = try c.decode(MBTalkStatus.self, forKey: .status)
        messages = try c.decode([MBChatMessage].self, forKey: .messages)
        options = try c.decode([MBChatOption].self, forKey: .options)
        allowsFreeText = try c.decode(Bool.self, forKey: .allowsFreeText)
        expiry = try c.decodeIfPresent(Date.self, forKey: .expiry)
        messageID = try c.decodeIfPresent(Int.self, forKey: .messageID)
        route = (try? c.decodeIfPresent(NavRoute.self, forKey: .route)) ?? nil
    }
}

extension MBIcon: Codable {}

extension MBArtKey: Codable {
    private enum Tag: String, Codable { case file, cell, face, avatarHead, painting }

    private enum CodingKeys: String, CodingKey { case tag, a, b, n }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(Tag.self, forKey: .tag) {
        case .file: self = .file(try c.decode(String.self, forKey: .a))
        case .cell: self = .cell(sheet: try c.decode(String.self, forKey: .a), cell: try c.decode(String.self, forKey: .b))
        case .face: self = .face(try c.decode(String.self, forKey: .a))
        case .avatarHead: self = .avatarHead(lookHash: try c.decode(Int.self, forKey: .n))
        case .painting: self = .painting(try c.decode(String.self, forKey: .a))
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .file(let a):
            try c.encode(Tag.file, forKey: .tag)
            try c.encode(a, forKey: .a)
        case .cell(let sheet, let cell):
            try c.encode(Tag.cell, forKey: .tag)
            try c.encode(sheet, forKey: .a)
            try c.encode(cell, forKey: .b)
        case .face(let a):
            try c.encode(Tag.face, forKey: .tag)
            try c.encode(a, forKey: .a)
        case .avatarHead(let hash):
            try c.encode(Tag.avatarHead, forKey: .tag)
            try c.encode(hash, forKey: .n)
        case .painting(let a):
            try c.encode(Tag.painting, forKey: .tag)
            try c.encode(a, forKey: .a)
        }
    }
}

extension NavRoute: Codable {
    init(from decoder: Decoder) throws {
        let key = try decoder.singleValueContainer().decode(String.self)
        guard let route = NavRoute.fromKey(key) else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: key))
        }
        self = route
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(key)
    }

    private static func fromKey(_ key: String) -> NavRoute? {
        let parts = key.split(separator: ".").map { String($0) }
        guard let head = parts.first else { return nil }
        switch (head, parts.count) {
        case ("market", 1): return .app(.market)
        case ("newCompany", 1): return .newCompany
        case ("pass", 2): return parts[1] == "buy" ? .passBuy : parts[1] == "rewards" ? .passRewards : nil
        case ("pass", 4): return parts[1] == "reward" ? Int(parts[2]).map { NavRoute.passReward($0, parts[3] == "1") } : nil
        case ("customise", 1): return .customise
        case ("gallery", 1): return .gallery
        case ("company", 2): return Int(parts[1]).map { NavRoute.company($0) }
        case ("company", 3):
            guard let id = Int(parts[1]), let section = CompanySection(key: parts[2]) else { return nil }
            return .companyAt(id, section)
        case ("hire", 2): return Int(parts[1]).map { NavRoute.hire($0) }
        case ("group", 2): return GroupPage(rawValue: parts[1]).map { NavRoute.groupPage($0) }
        case ("entityOwners", 2): return .entityOwners(parts[1])
        case ("app", 2): return parts[1] == "homes" ? .house("") : PhoneLink(key: parts[1]).map { $0.route }
        case ("house", 1): return .house("")
        case ("house", 2): return .house(parts[1])
        case ("funding", 2...): return .funding(parts.dropFirst().joined(separator: "."))
        default: return nil
        }
    }
}
