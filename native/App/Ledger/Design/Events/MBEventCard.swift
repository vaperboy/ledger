import SwiftUI
import Countries

extension GameStore {
    func perform(_ action: MBEventAction) {
        switch action {
        case .route(let route): push(route)
        case .company(let id, let section): openCompany(id, section: section)
        case .groupEntity(let id, let section): openGroupEntity(companyID: id, section: section)
        case .bank(let tab): openBank(.personal, tab: tab)
        case .message(let id): openMessage(id)
        case .app(let app): openApp(app)
        case .unlock(let prompt): unlockQueue.append(prompt)
        case .answer, .dismiss: break
        }
    }
}

struct MBEventCard: View, Equatable {
    let event: MBEvent
    let onOpen: () -> Void
    let onDismiss: () -> Void

    @Environment(GameStore.self) private var store
    @Environment(MBEventCenter.self) private var center
    @Environment(\.mbMotion) private var motion
    @State private var drag: CGFloat = 0
    @State private var gone = false
    @State private var entered = false
    @State private var flash = false
    @State private var sealIn = true
    @State private var leadSaturation: Double = 1
    @State private var leadOpacity: Double = 1
    @State private var leadX: CGFloat = 0
    @State private var leadY: CGFloat = 0
    @State private var teamCount: Int
    @State private var wage: Double
    @State private var flight = 2
    @State private var newRing = false
    @State private var bandBrightness: Double = 0
    @State private var shakeTick = 0
    @State private var lawTick = 0

    init(event: MBEvent, onOpen: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.event = event
        self.onOpen = onOpen
        self.onDismiss = onDismiss
        var leaving = false
        var greyed = false
        if case .portrait(_, _, true)? = event.lead { leaving = true }
        if case .crest(_, true)? = event.lead { greyed = true }
        _leadSaturation = State(initialValue: leaving || greyed ? 0 : 1)
        _leadOpacity = State(initialValue: leaving ? 0.5 : greyed ? 0.6 : 1)
        _leadX = State(initialValue: leaving ? -12 : 0)
        _leadY = State(initialValue: greyed ? 6 : 0)
        _teamCount = State(initialValue: event.team?.countAfter ?? 0)
        _wage = State(initialValue: event.team?.wageAfter ?? 0)
    }

    static func == (a: MBEventCard, b: MBEventCard) -> Bool { a.event == b.event }

    private var currency: Currency? { store.engine?.homeCurrency }

    private var hasGoldEdge: Bool {
        event.goldEdge || (event.family == .moneyIn && event.amount != nil && event.isLarge)
    }

    private var edge: AnyShapeStyle {
        hasGoldEdge ? AnyShapeStyle(MB.brassEdge) : AnyShapeStyle(MB.cardHair)
    }

    private var spokenLabel: String {
        var s = event.title.isEmpty ? event.text : event.title + ": " + event.text
        if let a = event.amount, let c = currency {
            s += ", " + MBMoneyFormat.parts(a, currency: c, signed: true, short: false).spoken
        }
        return s
    }

    private var isLargePortrait: Bool {
        if case .portrait(_, let size, _)? = event.lead { return size == .l }
        if case .portraitWithCrest? = event.lead { return true }
        return false
    }

    private var isLeaving: Bool {
        if case .portrait(_, _, true)? = event.lead { return true }
        return false
    }

    private var isGreyedCrest: Bool {
        if case .crest(_, true)? = event.lead { return true }
        return false
    }

    private var isPicture: Bool {
        if case .picture? = event.lead { return true }
        return false
    }

    private var isRivalPair: Bool {
        if case .crestPair? = event.lead { return event.family == .rival }
        return false
    }

    private var isLawGlyph: Bool {
        if case .glyph? = event.lead { return event.family == .law }
        return false
    }

    private var joins: Bool { event.team != nil && event.family == .personJoins }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let painting = event.painting {
                MBPictureBand(art: .painting(painting), kind: event.caption ?? "", height: 84)
                    .brightness(bandBrightness)
                    .padding(.horizontal, -MB.Space.l)
                    .padding(.top, -MB.Space.l)
            }
            Button(action: open) { row }
                .buttonStyle(MBPressStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel)
                .accessibilityAddTraits(.isButton)
            if let team = event.team { teamStrip(team) }
            if !choices.isEmpty {
                HStack(spacing: MB.Space.s) {
                    ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                        MBChip(title: choice.title) { store.perform(choice.action) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay(alignment: .leading) {
            Rectangle().fill(event.family.tone).frame(width: 2).padding(.vertical, MB.Space.s)
        }
        .overlay(shape.strokeBorder(edge, lineWidth: MB.Stroke.hair))
        .overlay(shape.strokeBorder(MB.brassHi, lineWidth: 1.5).opacity(flash ? 1 : 0).allowsHitTesting(false))
        .overlay(alignment: .topTrailing) {
            if let seal = event.seal {
                MBSeal(text: seal, feel: nil, cue: nil)
                    .scaleEffect(sealIn || motion.reduceMotion ? 1 : 1.3)
                    .opacity(sealIn ? 1 : 0)
                    .padding(MB.Space.s)
            }
        }
        .contentShape(shape)
        .offset(x: drag)
        .opacity(gone ? 0 : (entered ? 1 : 0))
        .offset(y: entered || motion.reduceMotion ? 0 : 24)
        .scaleEffect(entered || motion.reduceMotion ? 1 : 0.96)
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { v in drag = min(0, v.translation.width) }
                .onEnded { v in
                    if v.translation.width < -80 {
                        withAnimation(MBMotion.exit) { drag = -400; gone = true }
                        Task {
                            await Motion.sleep(0.3)
                            onDismiss()
                        }
                    } else {
                        withAnimation(MBMotion.release) { drag = 0 }
                    }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("event-card")
        .onAppear { arrive() }
    }

    private var choices: [MBEventChoice] {
        let allowed = event.choices.filter { choice in
            switch choice.action {
            case .route, .company, .app, .bank, .groupEntity, .unlock: return true
            case .answer, .message, .dismiss: return false
            }
        }
        return Array(allowed.prefix(2))
    }

    private func open() {
        if let action = event.action {
            store.perform(action)
        } else if let link = event.link {
            store.push(link)
        } else {
            onOpen()
        }
    }

    private var row: some View {
        HStack(alignment: .top, spacing: MB.Space.gutter) {
            lead
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let caption = event.caption, event.painting == nil {
                    Text(caption).mbText(.micro, color: MB.inkFaint).lineLimit(1)
                }
                if !event.title.isEmpty { Text(event.title).mbText(.name, color: MB.ink).lineLimit(2) }
                Text(event.text).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let a = event.amount, let c = currency {
                MBMoney(amount: a, currency: c, role: .cardFigure, kind: .change)
            } else if let pill = event.pill {
                MBPill(text: pill.text, direction: pill.up == true ? .up : pill.up == false ? .down : .flat)
            }
        }
        .frame(maxWidth: .infinity, minHeight: isLargePortrait ? 120 : 84, alignment: .leading)
    }

    @ViewBuilder
    private var lead: some View {
        Group {
            switch event.lead {
            case .glyph(let icon)?:
                glyphWell(icon)
            case .portrait(let face, let size, _)?:
                MBPortrait(face: face, mood: nil, size: size, label: event.title, state: newRing ? .new : .rest)
            case .portraitWithCrest(let face, let crest)?:
                MBPortrait(face: face, mood: nil, size: .l, label: event.title, state: newRing ? .new : .rest)
                    .overlay(alignment: .topTrailing) {
                        MBCrestWell(art: crest, size: .s44, label: event.title).offset(x: 14)
                    }
            case .crest(let art, _)?:
                MBCrestWell(art: art, size: .s44, label: event.title)
            case .crestPair(let a, let b)?:
                HStack(spacing: -12) {
                    MBCrestWell(art: a, size: .s44, label: event.title)
                        .offset(x: isRivalPair && !entered && !motion.reduceMotion ? 24 : 0)
                    MBCrestWell(art: b, size: .s44, label: event.title)
                }
            case .picture(let art)?:
                if let art {
                    MBArt(art)
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                } else {
                    glyphWell(event.family.glyph)
                }
            case nil:
                defaultLead
            }
        }
        .saturation(leadSaturation)
        .opacity(leadOpacity)
        .offset(x: leadX, y: leadY)
        .modifier(MBCardShake(tick: shakeTick))
        .keyframeAnimator(initialValue: 0.0, trigger: lawTick) { view, y in
            view.offset(y: y)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(2, duration: 0.09)
                LinearKeyframe(0, duration: 0.09)
            }
        }
    }

    @ViewBuilder
    private var defaultLead: some View {
        if event.face != nil {
            MBPortrait(face: event.face, mood: nil, size: .m, label: event.title)
        } else if event.crest != nil {
            MBCrestWell(art: event.crest, size: .s44, label: event.title)
        } else {
            glyphWell(event.family.glyph)
        }
    }

    private func glyphWell(_ icon: MBIcon) -> some View {
        MBIconView(icon, size: 20, color: event.family.tone)
            .frame(width: 44, height: 44)
            .background(Circle().fill(MB.well))
            .overlay(Circle().strokeBorder(MB.hairFaint, lineWidth: 1))
    }

    private func teamStrip(_ team: MBTeamStrip) -> some View {
        let faces = Array(team.faces.prefix(5))
        let settled = flight >= 2
        return HStack(spacing: MB.Space.m) {
            HStack(spacing: -8) {
                ForEach(Array(faces.enumerated()), id: \.offset) { index, face in
                    let last = index == faces.count - 1
                    MBPortrait(face: face, mood: nil, size: .xs, label: "Team member")
                        .opacity(joins && last && !settled ? 0 : 1)
                }
            }
            .offset(x: joins && flight == 1 ? -8 : 0)
            VStack(alignment: .leading, spacing: 2) {
                Text("Team").mbText(.micro, color: MB.inkFaint)
                Text("\(teamCount)")
                    .mbText(.rowFigure, color: MB.ink)
                    .contentTransition(.numericText(value: Double(teamCount)))
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text("Wages a month").mbText(.micro, color: MB.inkFaint)
                if let c = currency {
                    MBRollingFigure(value: wage, currency: c, role: .rowFigure, kind: .cost, feedback: false)
                }
            }
        }
        .overlay(alignment: .leading) {
            if joins, flight == 1, let face = faces.last {
                MBPortrait(face: face, mood: nil, size: .xs, label: "New team member")
                    .scaleEffect(28.0 / 24.0)
                    .offset(x: 24 + CGFloat(max(0, faces.count - 1)) * 16, y: 0)
                    .transition(.identity)
            }
        }
    }

    private func arrive() {
        let posted = center.postedAt[event.id]
        let fresh = posted.map { Date().timeIntervalSince($0) < 1.0 } ?? false
        guard fresh else {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { entered = true }
            return
        }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { stageStart() }
        Task { @MainActor in await run() }
    }

    private func stageStart() {
        if isLeaving || isGreyedCrest {
            leadSaturation = 1
            leadOpacity = 1
            leadX = 0
            leadY = 0
        }
        if let team = event.team {
            teamCount = team.countBefore
            wage = team.wageBefore
            if joins { flight = 0 }
        }
        if event.family == .weather, event.painting != nil { bandBrightness = -0.2 }
        if event.seal != nil { sealIn = false }
    }

    private func cue() {
        guard !center.isHolding else { return }
        if let feel = event.feel { MBHaptics.play(feel) }
        if let sound = event.sound { MBSound.play(sound) }
    }

    private func run() async {
        var clock = 0.0
        func wait(until t: Double) async {
            if t > clock { await Motion.sleep(t - clock); clock = t }
        }
        withAnimation(MBMotion.enter) { entered = true }
        if isRivalPair { clock = 0 }
        if event.family == .weather, event.painting != nil {
            withAnimation(.easeOut(duration: 0.5).speed(MBMotion.speed)) { bandBrightness = 0 }
        }
        if isLawGlyph { lawTick += 1 }
        if isRivalPair { await wait(until: 0.15) }
        if hasGoldEdge {
            await wait(until: 0.12)
            withAnimation(MBMotion.flashIn) { flash = true }
            await wait(until: 0.44)
            withAnimation(MBMotion.flashOut) { flash = false }
        }
        if isPicture {
            await wait(until: 0.10)
            shakeTick += 1
        }
        if isLawGlyph {
            await wait(until: 0.18)
            lawTick += 1
        }
        if isGreyedCrest {
            await wait(until: 0.20)
            withAnimation(.easeInOut(duration: 0.4).speed(MBMotion.speed)) {
                leadSaturation = 0
                leadOpacity = 0.6
                leadY = motion.reduceMotion ? 0 : 6
            }
        }
        if isLeaving {
            await wait(until: 0.30)
            withAnimation(.easeInOut(duration: 0.6).speed(MBMotion.speed)) {
                leadSaturation = 0
                leadOpacity = 0.5
            }
            cue()
            await wait(until: 0.60)
            withAnimation(MBMotion.enter) { leadX = motion.reduceMotion ? 0 : -12 }
        }
        if event.seal != nil {
            await wait(until: 0.35)
            withAnimation(MBMotion.reward) { sealIn = true }
        }
        if joins {
            await wait(until: 0.35)
            withAnimation(MBMotion.fade) { newRing = true }
            await wait(until: 0.45)
            withAnimation(MBMotion.zoom) { flight = 1 }
            await wait(until: 0.87)
            withAnimation(MBMotion.roll) {
                flight = 2
                applyTeam()
            }
            cue()
        } else if event.team != nil {
            await wait(until: 0.87)
            withAnimation(MBMotion.roll) { applyTeam() }
        }
    }

    private func applyTeam() {
        guard let team = event.team else { return }
        teamCount = team.countAfter
        wage = team.wageAfter
    }
}

private struct MBCardShake: ViewModifier {
    var tick: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: tick) { view, x in
            view.offset(x: x)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(-4, duration: 0.05)
                LinearKeyframe(4, duration: 0.07)
                LinearKeyframe(-2, duration: 0.06)
                LinearKeyframe(0, duration: 0.05)
            }
        }
    }
}
