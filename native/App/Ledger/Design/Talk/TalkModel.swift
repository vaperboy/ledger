import Foundation
import GameCore

struct TalkChoice: Identifiable, Equatable, Codable {
    var id: String
    var label: String
    var value: String? = nil
    var blockedReason: String? = nil

    var shown: String { value ?? label }
}

struct TalkTerm: Identifiable, Equatable, Codable {
    var id: String
    var label: String
    var choices: [TalkChoice]
    var selectedID: String

    var selected: TalkChoice? { choices.first { (c: TalkChoice) -> Bool in c.id == selectedID } }
    var valueText: String { selected?.shown ?? "" }
}

struct TalkPatience: Equatable, Codable {
    var left: Int
    var total: Int

    var fraction: Double { total > 0 ? min(1, max(0, Double(left) / Double(total))) : 0 }
}

struct TalkTurn: Equatable {
    var reply: MBChatMessage?
    var attachments: [MBChatMessage]
    var track: MBChatMessage?
    var echo: MBChatMessage?
    var earlier: [MBChatMessage]
}

struct TalkModel: Equatable {
    var party: MBTalkParty
    var kind: MBTalkKind
    var title: String
    var status: MBTalkStatus
    var messages: [MBChatMessage]
    var options: [MBChatOption]
    var terms: [TalkTerm]
    var activeTermID: String?
    var patience: TalkPatience?
    var sendTitle: String
    var sendBlockedReason: String?
    var allowsFreeText: Bool

    init(talk: MBTalk, terms: [TalkTerm] = [], patience: TalkPatience? = nil, sendTitle: String = "Send offer") {
        party = talk.party
        kind = talk.kind
        title = talk.title
        status = talk.status
        messages = talk.messages
        options = talk.options
        self.terms = terms
        activeTermID = terms.first?.id
        self.patience = patience
        self.sendTitle = sendTitle
        sendBlockedReason = nil
        allowsFreeText = talk.allowsFreeText
    }

    var activeTerm: TalkTerm? { terms.first { (t: TalkTerm) -> Bool in t.id == activeTermID } }

    var hasTerms: Bool { !terms.isEmpty }

    var isOpen: Bool { status != .resolved && status != .closed }

    var turn: TalkTurn {
        let lastYours: Int? = messages.lastIndex { (m: MBChatMessage) -> Bool in m.kind == .yours }
        var echo: MBChatMessage?
        var end: Int = messages.count
        if let y = lastYours, y == messages.count - 1 {
            echo = messages[y]
            end = y
        }
        let before: ArraySlice<MBChatMessage> = messages[..<end]
        let start: Int = (before.lastIndex { (m: MBChatMessage) -> Bool in m.kind == .yours }).map { (i: Int) -> Int in i + 1 } ?? 0
        let tail: ArraySlice<MBChatMessage> = messages[start..<end]
        let said: [MBChatMessage] = tail.filter { (m: MBChatMessage) -> Bool in m.kind == .theirs }
        var reply: MBChatMessage?
        if let last = said.last {
            reply = MBChatMessage(id: last.id, kind: .theirs, sender: last.sender,
                                  text: said.map { (m: MBChatMessage) -> String in m.text }.joined(separator: "\n\n"), day: last.day)
        }
        var keep: Set<String> = Set(said.map { (m: MBChatMessage) -> String in m.id })
        var attachments: [MBChatMessage] = []
        var track: MBChatMessage?
        for kind in [MBChatMessage.Kind.offer, .figures, .vote] {
            if let m = tail.last(where: { (x: MBChatMessage) -> Bool in x.kind == kind }) { keep.insert(m.id) }
        }
        for m in tail where m.kind == .system { keep.insert(m.id) }
        if let m = tail.last(where: { (x: MBChatMessage) -> Bool in x.kind == .payTrack }) {
            track = m
            keep.insert(m.id)
        }
        for m in tail where keep.contains(m.id) && m.kind != .theirs && m.kind != .payTrack { attachments.append(m) }
        if let e = echo { keep.insert(e.id) }
        for m in messages where m.kind == .yours && m.delivery == .failed && !keep.contains(m.id) {
            keep.insert(m.id)
            attachments.append(m)
        }
        let earlier: [MBChatMessage] = messages.filter { (m: MBChatMessage) -> Bool in !keep.contains(m.id) && m.kind != .payTrack }
        return TalkTurn(reply: reply, attachments: attachments, track: track, echo: echo, earlier: earlier)
    }

    var earlierCount: Int { turn.earlier.count }

    var termSummary: String {
        terms.map { (t: TalkTerm) -> String in "\(t.label) \(t.valueText)" }.joined(separator: ", ")
    }

    @discardableResult
    mutating func select(term termID: String, choice choiceID: String) -> Bool {
        guard let i = terms.firstIndex(where: { (t: TalkTerm) -> Bool in t.id == termID }),
              let c = terms[i].choices.first(where: { (x: TalkChoice) -> Bool in x.id == choiceID }),
              c.blockedReason == nil else { return false }
        terms[i].selectedID = choiceID
        activeTermID = termID
        return true
    }

    mutating func focus(term termID: String) {
        guard terms.contains(where: { (t: TalkTerm) -> Bool in t.id == termID }) else { return }
        activeTermID = termID
    }

    mutating func say(_ text: String, id: String = UUID().uuidString, delivery: MBChatMessage.Delivery = .sent) {
        messages.append(MBChatMessage(id: id, kind: .yours, text: text, delivery: delivery))
    }

    mutating func apply(_ step: MBTalkStep) {
        for m in step.messages {
            if let i = messages.firstIndex(where: { (x: MBChatMessage) -> Bool in x.id == m.id }) {
                messages[i] = m
            } else {
                messages.append(m)
            }
        }
        options = step.options
        status = step.status
        if let mood = step.mood { party.mood = mood }
        if let next = step.terms {
            let keep: String? = activeTermID
            terms = next
            activeTermID = next.contains(where: { (t: TalkTerm) -> Bool in t.id == keep }) ? keep : next.first?.id
        }
        if let patience = step.patience { self.patience = patience }
        if let title = step.sendTitle { sendTitle = title }
        sendBlockedReason = step.sendBlockedReason
    }

    mutating func answer(_ option: MBChatOption, reply: (MBChatOption) -> MBTalkStep?) {
        let before: [MBChatOption] = options
        let was: MBTalkStatus = status
        say(option.title)
        options = []
        status = .waiting
        if let step = reply(option) {
            apply(step)
        } else {
            options = before
            status = was
        }
    }

    mutating func choose(term termID: String, choice choiceID: String, reply: (TalkModel, String, String) -> MBTalkStep?) {
        guard select(term: termID, choice: choiceID) else { return }
        if let step = reply(self, termID, choiceID) { apply(step) }
    }

    mutating func send(reply: (TalkModel) -> MBTalkStep?) {
        let summary: String = termSummary
        let was: MBTalkStatus = status
        say(summary.isEmpty ? sendTitle : summary)
        status = .waiting
        if let step = reply(self) {
            apply(step)
        } else {
            status = was
        }
    }

    mutating func absorb(_ next: MBTalk) {
        let known: Set<String> = Set(messages.map { (m: MBChatMessage) -> String in m.id })
        let fresh: [MBChatMessage] = next.messages.filter { (m: MBChatMessage) -> Bool in Self.isServerLine(m.id) && !known.contains(m.id) }
        messages += fresh
        for m in next.messages {
            guard let i = messages.firstIndex(where: { (x: MBChatMessage) -> Bool in x.id == m.id }) else { continue }
            if messages[i].payTrack != m.payTrack { messages[i].payTrack = m.payTrack }
            if messages[i].offer != m.offer { messages[i].offer = m.offer }
            if messages[i].delivery != m.delivery { messages[i].delivery = m.delivery }
        }
        if let marked = next.messages.last(where: { (m: MBChatMessage) -> Bool in m.kind == .yours && m.receipt != nil }) {
            let mine: Int? = messages.lastIndex { (m: MBChatMessage) -> Bool in m.kind == .yours }
            for i in messages.indices where messages[i].kind == .yours { messages[i].receipt = i == mine && messages[i].text == marked.text ? marked.receipt : nil }
        }
        if !options.isEmpty, !next.options.isEmpty, options.first?.id == next.options.first?.id, options != next.options {
            options = next.options
        }
    }

    static func isServerLine(_ id: String) -> Bool {
        id.count > 1 && id.first == "s" && id.dropFirst().allSatisfy { (c: Character) -> Bool in c.isNumber }
    }
}

struct TalkBranch {
    var answer: (MBChatOption) -> MBTalkStep? = { (_: MBChatOption) -> MBTalkStep? in nil }
    var select: (TalkModel, String, String) -> MBTalkStep? = { (_: TalkModel, _: String, _: String) -> MBTalkStep? in nil }
    var send: (TalkModel) -> MBTalkStep? = { (_: TalkModel) -> MBTalkStep? in nil }
    var sendText: ((String, String) -> Void)? = nil
    var retry: ((String) -> Void)? = nil
    var trackMoved: (String, Double) -> Void = { (_: String, _: Double) -> Void in }
    var walkAway: (() -> Void)? = nil
    var onBack: (() -> Void)? = nil
    var report: (() -> Void)? = nil
}
