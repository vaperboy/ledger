import SwiftUI
import GameCore
import OnlineLogic

struct TalkScreen: View {
    let branch: TalkBranch
    var live: MBTalk? = nil
    var sheet: MBAppLook? = nil

    @Environment(GameStore.self) private var store
    @State private var model: TalkModel
    @State private var draft = ""
    @State private var areaHeight: CGFloat = 0
    private let talkID: String

    init(talk: MBTalk, terms: [TalkTerm] = [], patience: TalkPatience? = nil, sendTitle: String = "Send offer",
         branch: TalkBranch = TalkBranch(), live: MBTalk? = nil, sheet: MBAppLook? = nil) {
        self.branch = branch
        self.live = live
        self.sheet = sheet
        talkID = talk.id
        _model = State(initialValue: TalkModel(talk: talk, terms: terms, patience: patience, sendTitle: sendTitle))
    }

    private var limit: Double? {
        guard let currency = store.engine?.homeCurrency else { return nil }
        return ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: currency)
    }

    private var onePage: Bool {
        TalkTray.scrollsAsOnePage(hasTerms: model.hasTerms, hasComposer: branch.sendText != nil && model.allowsFreeText,
                                  hasTrack: model.turn.track != nil)
    }

    private func tray(cap: CGFloat?) -> some View {
        TalkTray(model: model, limit: limit, optionsHeight: cap,
                 canWalkAway: branch.walkAway != nil, composerText: branch.sendText == nil ? nil : $draft,
                 onFocus: { (t: TalkTerm) -> Void in model.focus(term: t.id) },
                 onChoose: { (t: TalkTerm, c: TalkChoice) -> Void in choose(t, c) },
                 onSend: send, onWalkAway: { branch.walkAway?() }, onPick: pick,
                 onText: sendText, onTrack: { (id: String, v: Double) -> Void in branch.trackMoved(id, v) })
    }

    @ViewBuilder private var talk: some View {
        if onePage {
            ScrollView {
                VStack(spacing: 0) {
                    TalkHeader(model: model)
                    TalkReply(model: model, scrolls: false, onRetry: branch.retry)
                    Spacer(minLength: 0)
                    tray(cap: nil)
                }
                .frame(minHeight: areaHeight)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        } else {
            VStack(spacing: 0) {
                TalkHeader(model: model)
                TalkReply(model: model, onRetry: branch.retry)
                tray(cap: areaHeight > 0 ? TalkTray.cap(forScreen: areaHeight) : nil)
            }
        }
    }

    var body: some View {
        talk
        .frame(maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
            if abs(h - areaHeight) > 0.5 { areaHeight = h }
        }
        .modifier(TalkSheet(look: sheet))
        .mbScreen(title: model.party.name, subtitle: model.party.role, trailing: {
            if let report = branch.report {
                MBRoundButton(icon: .warning, label: "Report or block", size: 44) { report() }
                    .accessibilityIdentifier("talk-report")
            }
        })
        .mbBack(branch.onBack)
        .accessibilityElement(children: .contain)
        .onChange(of: live) { _, next in if let next { model.absorb(next) } }
        .onAppear { store.events.beginTask(talkID) }
        .onDisappear { store.events.endTask(talkID) }
        .onChange(of: model.status) { old, next in settled(from: old, to: next) }
    }

    private func settled(from old: MBTalkStatus, to next: MBTalkStatus) {
        guard next == .resolved, old != .resolved else { return }
        let bad: Bool = model.messages.contains { (m: MBChatMessage) -> Bool in m.figures.contains { (f: MBChatFigure) -> Bool in f.tone == .loss } }
        MBHaptics.play(bad ? .outcomeBad : .outcomeGood)
        MBSound.play(bad ? .outcomeBad : .outcomeGood)
    }

    private func pick(_ option: MBChatOption) {
        model.answer(option, reply: branch.answer)
    }

    private func choose(_ term: TalkTerm, _ choice: TalkChoice) {
        if choice.blockedReason != nil {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            return
        }
        MBHaptics.play(.select)
        model.choose(term: term.id, choice: choice.id, reply: branch.select)
    }

    private func send() {
        model.send(reply: branch.send)
    }

    private func sendText(_ line: String) {
        let id: String = RequestKey.make()
        model.say(line, id: id, delivery: .sending)
        branch.sendText?(line, id)
    }
}

private struct TalkSheet: ViewModifier {
    let look: MBAppLook?

    @ViewBuilder func body(content: Content) -> some View {
        if let look {
            content
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: look.radii.card, topTrailingRadius: look.radii.card, style: .continuous)
                        .fill(look.ground)
                        .ignoresSafeArea(edges: .bottom)
                }
                .preference(key: MBBarBackingKey.self, value: look.well)
                .mbPhoneStyle(look)
        } else {
            content
        }
    }
}
