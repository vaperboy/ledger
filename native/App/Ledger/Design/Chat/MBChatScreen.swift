import SwiftUI

struct MBChatScreen: View {
    let onAnswer: (MBChatOption) -> MBTalkStep?
    let onSend: ((String) -> Void)?
    var onSeen: ((Int) -> Void)? = nil
    var onBack: (() -> Void)? = nil
    var live: MBTalk? = nil
    var onPayChange: ((String, Double) -> Void)? = nil

    @Environment(GameStore.self) private var store
    @Environment(\.mbMotion) private var motion

    @State private var talk: MBTalk
    @State private var shown: Int
    @State private var typing = false
    @State private var trayUp: Bool
    @State private var shownStatus: MBTalkStatus
    @State private var skip = false
    @State private var playing = false
    @State private var afterPick = false
    @State private var draft = ""
    @State private var areaHeight: CGFloat = 0
    private let instant: Bool

    init(talk: MBTalk, seen: Int = 0, onAnswer: @escaping (MBChatOption) -> MBTalkStep? = { _ in nil },
         onSend: ((String) -> Void)? = nil, onSeen: ((Int) -> Void)? = nil, onBack: (() -> Void)? = nil,
         live: MBTalk? = nil, onPayChange: ((String, Double) -> Void)? = nil) {
        let placed: Int = min(max(seen, 0), talk.messages.count)
        let complete: Bool = placed >= talk.messages.count
        instant = complete
        self.onAnswer = onAnswer
        self.onSend = onSend
        self.onSeen = onSeen
        self.onBack = onBack
        self.live = live
        self.onPayChange = onPayChange
        _talk = State(initialValue: talk)
        _shown = State(initialValue: placed)
        _trayUp = State(initialValue: complete && talk.status == .needsAnswer && !talk.options.isEmpty)
        _shownStatus = State(initialValue: complete ? talk.status : .waiting)
    }

    private var limit: Double? {
        guard let currency = store.engine?.homeCurrency else { return nil }
        return ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: currency)
    }

    private var showsComposer: Bool {
        talk.allowsFreeText && onSend != nil && talk.status != .resolved && talk.status != .closed
    }

    var body: some View {
        VStack(spacing: 0) {
            MBChatHeader(party: talk.party, status: shownStatus, title: talk.title, fallbackIcon: talk.kind.icon, trade: talk.kind.isTrade)
            MBChatThread(messages: Array(talk.messages.prefix(shown)), channel: talk.kind.channel, typing: typing,
                         animatesVote: !instant, trayUp: trayUp, onPayChange: { (id: String, v: Double) -> Void in onPayChange?(id, v) }, onTap: { skip = true })
            if trayUp {
                MBChatAnswerCards(options: talk.options, limit: limit, note: talk.kind.isTrade ? nil : "Your decision will change next week's cash.",
                                  maxHeight: areaHeight > 0 ? MBChatAnswerCards.cap(forScreen: areaHeight) : nil, onPick: pick)
                    .id(talk.messages.count)
                    .transition(.mbSheet)
                    .zIndex(1)
            } else if showsComposer {
                MBChatComposer(text: $draft, chips: [], onSend: send)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
            if abs(h - areaHeight) > 0.5 { areaHeight = h }
        }
        .mbScreen(title: talk.party.name, subtitle: talk.party.role)
        .mbBack(onBack)
        .accessibilityElement(children: .contain)
        .onChange(of: live) { _, next in if let next { absorb(next) } }
        .onAppear {
            store.events.beginTask(talk.id)
            play(lead: true)
        }
        .onDisappear {
            store.events.endTask(talk.id)
            onSeen?(shown)
        }
    }

    private static func isServerLine(_ id: String) -> Bool {
        id.count > 1 && id.first == "s" && id.dropFirst().allSatisfy { (c: Character) -> Bool in c.isNumber }
    }

    private func absorb(_ next: MBTalk) {
        let known: Set<String> = Set(talk.messages.map { (m: MBChatMessage) -> String in m.id })
        let fresh: [MBChatMessage] = next.messages.filter { (m: MBChatMessage) -> Bool in Self.isServerLine(m.id) && !known.contains(m.id) }
        if !fresh.isEmpty {
            talk.messages += fresh
            play()
        }
        for m in next.messages {
            guard let i = talk.messages.firstIndex(where: { (x: MBChatMessage) -> Bool in x.id == m.id }) else { continue }
            if talk.messages[i].payTrack != m.payTrack { talk.messages[i].payTrack = m.payTrack }
            if talk.messages[i].offer != m.offer { talk.messages[i].offer = m.offer }
        }
        if trayUp, !next.options.isEmpty, talk.options.first?.id == next.options.first?.id, talk.options != next.options {
            talk.options = next.options
        }
    }

    private func pause(_ seconds: Double) async {
        var left: Double = seconds
        while left > 0, !skip {
            let slice: Double = min(left, 0.05)
            try? await Task.sleep(for: .seconds(slice))
            left -= slice
        }
    }

    private func play(lead: Bool = false) {
        guard !playing else { return }
        guard shown < talk.messages.count else { settle(); return }
        playing = true
        skip = false
        Task { @MainActor in
            if lead { await pause(0.4) }
            await run()
            playing = false
            onSeen?(shown)
        }
    }

    private func run() async {
        while shown < talk.messages.count {
            if skip {
                typing = false
                withAnimation(MBMotion.fade) { shown = talk.messages.count }
                break
            }
            let m: MBChatMessage = talk.messages[shown]
            let previous: MBChatMessage? = shown > 0 ? talk.messages[shown - 1] : nil
            if m.kind == .theirs {
                if previous?.kind == .yours { await pause(0.4) }
                let sameRun: Bool = previous?.kind == .theirs && previous?.sender?.name == m.sender?.name
                withAnimation(MBMotion.enter) { typing = true }
                await pause(motion.reduceMotion ? 0.3 : (sameRun ? 0.4 : 0.6))
                typing = false
            }
            withAnimation(MBMotion.enter) { shown += 1 }
            feedback(m, previous: previous)
            await pause(motion.reduceMotion ? 0 : MBMotion.stagger)
        }
        await pause(0.12)
        settle()
    }

    private func settle() {
        withAnimation(MBMotion.fade) { shownStatus = talk.status }
        if afterPick, talk.status == .resolved {
            let bad: Bool = talk.messages.contains { (m: MBChatMessage) -> Bool in m.figures.contains { $0.tone == .loss } }
            MBHaptics.play(bad ? .outcomeBad : .outcomeGood)
            MBSound.play(bad ? .outcomeBad : .outcomeGood)
        }
        afterPick = false
        guard talk.status == .needsAnswer, !talk.options.isEmpty else { return }
        withAnimation(MBMotion.enter) { trayUp = true }
    }

    private func feedback(_ m: MBChatMessage, previous: MBChatMessage?) {
        switch m.kind {
        case .theirs:
            let sameRun: Bool = previous?.kind == .theirs && previous?.sender?.name == m.sender?.name
            if !sameRun {
                MBHaptics.play(.tick)
                MBSound.play(.toast)
            }
            AccessibilityNotification.Announcement("\(m.sender?.name ?? "Them") says: \(m.text)").post()
        case .yours:
            MBHaptics.play(.press)
            MBSound.play(.tap)
        case .offer, .figures:
            MBHaptics.play(.cardLand)
        case .system, .payTrack, .vote:
            break
        }
    }

    private func pick(_ option: MBChatOption) {
        withAnimation(MBMotion.exit) { trayUp = false }
        afterPick = true
        shownStatus = .waiting
        talk.options = []
        talk.status = .waiting
        talk.messages.append(MBChatMessage(id: UUID().uuidString, kind: .yours, text: option.title, delivery: .sent))
        if let step = onAnswer(option) {
            talk.messages += step.messages
            talk.options = step.options
            talk.status = step.status
            if let mood = step.mood { talk.party.mood = mood }
        }
        skip = false
        play()
    }

    private func send(_ line: String) {
        let m = MBChatMessage(id: UUID().uuidString, kind: .yours, text: line, delivery: .sent)
        talk.messages.append(m)
        withAnimation(MBMotion.enter) { shown = talk.messages.count }
        onSend?(line)
    }
}
