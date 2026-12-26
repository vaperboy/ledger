import SwiftUI
import Countries
import Simulation

struct MBAlarmStage: View {
    @Environment(MBEventCenter.self) private var center
    @Environment(\.mbMotion) private var motion
    @State private var shownID: String?

    private var event: MBEvent? {
        guard let e = center.stage, e.level == .alarm else { return nil }
        return e
    }

    var body: some View {
        ZStack {
            if let e = event, shownID == e.id {
                ground(e)
                    .transition(.opacity)
                MBAlarmCard(event: e)
                    .mbPopupDressed()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbPopupHost()
                    .transition(.mbCard)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(MBMotion.fade, value: shownID)
        .task(id: event?.id) {
            guard let e = event else {
                shownID = nil
                return
            }
            await MBMotion.sleep(motion.reduceMotion ? 0.15 : 0.7)
            guard !Task.isCancelled else { return }
            shownID = e.id
        }
        .accessibilityAddTraits(shown ? .isModal : [])
    }

    private var shown: Bool { event.map { $0.id == shownID } ?? false }

    private func ground(_ e: MBEvent) -> some View {
        ZStack {
            MB.alarmGround
            if let p = e.painting {
                MBArtCover(key: .painting(p), alignment: .top)
                    .saturation(0.8)
                    .opacity(0.45)
                    .mask(
                        LinearGradient(
                            stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.5), .init(color: .clear, location: 0.8)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            RadialGradient(colors: [MB.alarm.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 360)
            MBGoldDust(layer: .far).opacity(0.4)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {}
    }
}

struct MBAlarmCard: View {
    let event: MBEvent

    @Environment(GameStore.self) private var store
    @Environment(MBEventCenter.self) private var center
    @Environment(\.mbMotion) private var motion
    @State private var settled = false
    @State private var revealed = false
    @State private var sealed = false
    @State private var opened: Int?

    private var alarm: MBAlarmContent {
        event.alarm ?? MBAlarmContent(glyph: event.family.glyph, paragraph: event.text)
    }

    private var currency: Currency? { store.engine?.homeCurrency }

    private var companyName: String? {
        guard let id = event.companyID else { return nil }
        return store.engine?.state.company(id)?.name
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Spacer(minLength: MB.Space.xxl * 3)
                    who
                    header
                    happened
                    if !alarm.portraits.isEmpty { portraits }
                    if !alarm.figures.isEmpty { figures }
                    if let weeks = alarm.weeks { weekBar(weeks) }
                    if let proceeds = alarm.proceeds, let cur = currency { proceedsBlock(proceeds, cur) }
                    if alarm.cost != nil { costRow }
                    if !alarm.votes.isEmpty { votes }
                    if let tally = alarm.tally { tallyBar(tally) }
                    if !alarm.rows.isEmpty { facts }
                    ForEach(Array(event.choices.enumerated()).filter { $0.element.amount != nil }, id: \.offset) { (i: Int, choice: MBEventChoice) in
                        choiceCard(choice, index: i)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            choices
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.m)
        .frame(maxWidth: 560, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .onAppear {
            AccessibilityNotification.Announcement("Alarm: " + event.title).post()
        }
        .task {
            if motion.reduceMotion {
                settled = true
                revealed = true
                sealed = true
                MBHaptics.play(.alarm)
                MBSound.play(.alarm)
                return
            }
            await MBMotion.sleep(0.25)
            settled = true
            MBHaptics.play(.alarm)
            MBSound.play(.alarm)
            await MBMotion.sleep(0.15)
            revealed = true
            await MBMotion.sleep(0.7)
            sealed = true
        }
    }

    private var who: some View {
        HStack(spacing: MB.Space.gutter) {
            if let name = companyName {
                CompanyCrest(art: event.crest, size: .s44, label: name)
            } else {
                MBIconView(alarm.glyph, size: 26, color: MB.alarmHi)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .background(Circle().fill(MB.alarmLo.opacity(0.5)))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let name = companyName { Text(name).mbText(.name, color: MB.alarmInk).lineLimit(2) }
                if let day = store.engine?.shortDay { Text(day).mbText(.caption, color: MB.alarmInk) }
            }
            Spacer(minLength: MB.Space.s)
            if let seal = alarm.seal {
                MBSeal(text: seal, tone: .alarm, feel: nil, cue: nil)
                    .opacity(sealed ? 1 : 0)
                    .mbSealLand(sealed)
            }
        }
    }

    private var header: some View {
        Text(event.title)
            .mbText(.momentTitle, color: MB.alarmInk)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("alarm-title")
    }

    private var happened: some View {
        Text(alarm.paragraph).mbText(.body, color: MB.alarmInk).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var facts: some View {
        VStack(spacing: 0) {
            ForEach(Array(alarm.rows.enumerated()), id: \.offset) { (i: Int, row: MBAlarmContent.Row) in
                if i > 0 { Rectangle().fill(MB.alarmInk.opacity(0.15)).frame(height: 1) }
                HStack(spacing: MB.Space.s) {
                    Text(row.label).mbText(.body, color: MB.alarmInk)
                    Spacer(minLength: MB.Space.s)
                    Text(row.value).mbText(.name, color: MB.alarmInk).multilineTextAlignment(.trailing)
                }
                .frame(minHeight: MB.Space.row)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var votes: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Board votes").mbText(.overline, color: MB.alarmInk)
            ForEach(Array(alarm.votes.enumerated()), id: \.offset) { (_: Int, vote: MBAlarmContent.Vote) in
                HStack(spacing: MB.Space.s) {
                    Text(vote.label).mbText(.body, color: MB.alarmInk).lineLimit(2)
                    Spacer(minLength: MB.Space.s)
                    Text("\(vote.count)").mbText(.rowFigure, color: MB.ink).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var costRow: some View {
        HStack(alignment: .center, spacing: MB.Space.gutter) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let cost = alarm.cost, let cur = currency {
                    Text(alarm.costLabel).mbText(.overline, color: MB.alarmInk)
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                        MBRollingFigure(
                            value: -cost,
                            format: { Self.text($0, cur) },
                            tint: MB.loss,
                            start: motion.reduceMotion ? .previous : .zero,
                            duration: MBMotion.long,
                            feedback: false
                        )
                        if let suffix = alarm.costSuffix {
                            Text(suffix).mbText(.caption, color: MB.alarmInk)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(alarm.costLabel + ", " + MBMoneyFormat.parts(-cost, currency: cur, signed: false, short: false).spoken + (alarm.costSuffix ?? ""))
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var figures: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.gutter) {
                ForEach(Array(alarm.figures.enumerated()), id: \.offset) { (_: Int, f: MBAlarmContent.Figure) in figure(f).frame(maxWidth: .infinity, alignment: .leading) }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                ForEach(Array(alarm.figures.enumerated()), id: \.offset) { (_: Int, f: MBAlarmContent.Figure) in figure(f) }
            }
        }
    }

    private func figure(_ f: MBAlarmContent.Figure) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(f.label).mbText(.caption, color: MB.alarmInk)
            Text(f.value).mbText(.dashFigure, color: f.hot ? MB.alarmHi : MB.alarmInk).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    private func weekBar(_ weeks: MBAlarmContent.Weeks) -> some View {
        let now: Int = min(max(weeks.total - weeks.left, 0), weeks.total - 1)
        return VStack(spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.xs) {
                ForEach(0..<weeks.total, id: \.self) { (i: Int) in
                    Capsule().fill(i == now ? MB.alarmHi : MB.alarmInk.opacity(0.2)).frame(height: 6)
                }
            }
            HStack(spacing: MB.Space.s) {
                Text("The bank gave you " + Figures.counted(weeks.total, "week", "weeks")).mbText(.micro, color: MB.alarmInk)
                Spacer(minLength: MB.Space.s)
                if weeks.left == 1 { Text("Last week").mbText(.micro, color: MB.alarmInk) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Figures.counted(weeks.left, "week", "weeks") + " left of " + Figures.counted(weeks.total, "week", "weeks"))
    }

    private func proceedsBlock(_ proceeds: MBAlarmContent.Proceeds, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(proceeds.label).mbText(.caption, color: MB.alarmInk)
            Text(Self.text(proceeds.amount, cur)).mbText(.dashFigure, color: MB.alarmHi).lineLimit(1).minimumScaleFactor(0.6)
            Text(proceeds.note).mbText(.caption, color: MB.alarmInk).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var portraits: some View {
        let shown = Array(alarm.portraits.prefix(6))
        let rest = alarm.portraits.count - shown.count
        return HStack(spacing: -10) {
            ForEach(Array(shown.enumerated()), id: \.offset) { i, key in
                MBPortrait(face: key, mood: nil, size: .s, label: "", ring: .none, state: .leaving)
                    .opacity(revealed ? 1 : 0)
                    .offset(y: revealed ? 0 : 8)
                    .animation(MBMotion.enter.delay(Double(min(i, 12)) * MBMotion.stagger), value: revealed)
            }
            if rest > 0 {
                Text("+\(rest)").mbText(.caption, color: MB.alarmInk).padding(.leading, MB.Space.l)
            }
        }
        .accessibilityHidden(true)
    }

    private func tallyBar(_ t: MBAlarmContent.Tally) -> some View {
        let total = max(t.yes + t.no, 0.0001)
        let yes = revealed ? t.yes / total : 0
        let no = revealed ? t.no / total : 0
        return VStack(spacing: MB.Space.xs) {
            if alarm.sides.count == 2 {
                HStack(spacing: MB.Space.s) {
                    Text(alarm.sides[0]).mbText(.caption, color: MB.alarmInk).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    Text(alarm.sides[1]).mbText(.caption, color: MB.alarmInk).multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            GeometryReader { proxy in
                let w = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(MBInk(MB.well))
                    Capsule().fill(MBInk(MB.litBrass)).frame(width: w * yes)
                    Capsule().fill(MBInk(MB.inkFaint)).frame(width: w * no).frame(maxWidth: .infinity, alignment: .trailing)
                    Rectangle().fill(MBInk(MB.ink)).frame(width: 2).position(x: w / 2, y: proxy.size.height / 2)
                }
                .clipShape(Capsule())
                .animation(MBMotion.gauge, value: revealed)
            }
            .frame(height: 8)
            Text("50%").mbText(.micro, color: MB.alarmInk)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Votes, \(Figures.percent(t.yes / total, decimals: 0)) in favour")
    }

    private var choices: some View {
        VStack(spacing: MB.Space.s) {
            if event.choices.isEmpty {
                Button { run(.dismiss) } label: {
                    Text("Understood").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("alert-continue")
            } else {
                ForEach(Array(event.choices.enumerated()).filter { $0.element.amount == nil }, id: \.offset) { (i: Int, choice: MBEventChoice) in
                    choiceButton(choice, index: i)
                }
                if event.choices.allSatisfy({ $0.amount != nil }) {
                    Text("Choose one to go on.").mbText(.caption, color: MB.alarmInk)
                        .accessibilityIdentifier("alarm-choose-one")
                }
            }
        }
    }

    private func choiceCard(_ choice: MBEventChoice, index: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text(choice.title).mbText(.name, color: MB.alarmInk).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                if let amount = choice.amount, let cur = currency {
                    MBMoney(amount: amount, currency: cur, role: .rowFigure, kind: .amount)
                }
            }
            if let refusal = choice.refusal {
                Text(refusal).mbText(.caption, color: MB.alarmInk).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("alarm-refusal-\(index)")
            } else if choice.style == .hold {
                MBConfirmButton(title: choice.title, doneTitle: choice.title, tone: .danger, identifier: "alarm-choice-\(index)") {
                    run(choice.action)
                }
            } else if opened == index, let amount = choice.amount {
                payStep(choice, amount: amount, index: index)
            } else {
                Button("Choose") {
                    MBHaptics.play(.press)
                    if (choice.amount ?? 0) > 0 {
                        withAnimation(MBMotion.enter) { opened = index }
                    } else {
                        run(choice.action)
                    }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .accessibilityLabel(spoken(choice))
                .accessibilityIdentifier("alarm-choice-\(index)")
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.alarmInk.opacity(0.08)))
    }

    @ViewBuilder
    private func payStep(_ choice: MBEventChoice, amount: Double, index: Int) -> some View {
        if let cur = currency, let cash = store.engine?.state.cash {
            moneyLine("You have", Self.text(cash, cur))
            moneyLine("Left after you pay", Self.text(cash - amount, cur))
        }
        HStack(spacing: MB.Space.s) {
            Button("Back") { withAnimation(MBMotion.enter) { opened = nil } }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .fixedSize()
                .accessibilityIdentifier("alarm-back")
            Button { run(choice.action) } label: {
                Text(currency.map { "Pay " + Self.text(amount, $0) } ?? choice.title).frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("alarm-choice-\(index)")
        }
    }

    private func moneyLine(_ label: String, _ value: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(label).mbText(.body, color: MB.alarmInk)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.name, color: MB.alarmInk).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func choiceButton(_ choice: MBEventChoice, index: Int) -> some View {
        if let refusal = choice.refusal {
            refusedChoice(choice, refusal: refusal, index: index)
        } else {
            liveChoice(choice, index: index)
        }
    }

    private func refusedChoice(_ choice: MBEventChoice, refusal: String, index: Int) -> some View {
        VStack(spacing: MB.Space.xxs) {
            Button {} label: { label(choice) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .disabled(true)
                .accessibilityIdentifier("alarm-choice-\(index)")
            Text(refusal)
                .mbText(.caption, color: MB.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("alarm-refusal-\(index)")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(choice.title + ", not available. " + refusal)
    }

    @ViewBuilder
    private func liveChoice(_ choice: MBEventChoice, index: Int) -> some View {
        let identifier = choice.action == .dismiss ? "alert-continue" : "alarm-choice-\(index)"
        switch choice.style {
        case .hold:
            MBConfirmButton(title: choice.title, doneTitle: choice.title, tone: .danger, identifier: identifier) {
                run(choice.action)
            }
        case .primary:
            Button { run(choice.action) } label: { label(choice) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier(identifier)
                .accessibilityLabel(spoken(choice))
        case .secondary:
            Button { run(choice.action) } label: { label(choice) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier(identifier)
                .accessibilityLabel(spoken(choice))
        }
    }

    private func label(_ choice: MBEventChoice) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(choice.title)
            Spacer(minLength: 0)
            if let amount = choice.amount, let cur = currency {
                MBMoney(amount: amount, currency: cur, role: .smallFigure, kind: .amount)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func spoken(_ choice: MBEventChoice) -> String {
        guard let amount = choice.amount, let cur = currency else { return choice.title }
        return choice.title + ", " + MBMoneyFormat.parts(amount, currency: cur, signed: false, short: false).spoken
    }

    private func run(_ action: MBEventAction) {
        store.perform(action, alarm: event)
        center.resolve(event.id)
    }

    private static func text(_ value: Double, _ cur: Currency) -> String {
        let p = MBMoneyFormat.parts(value, currency: cur, signed: false, short: false)
        return p.symbolTrails ? p.sign + p.digits + " " + p.symbol : p.sign + p.symbol + p.digits
    }
}
