import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation
import Employees

struct BoardRoomPlace: Identifiable, Equatable {
    var id: String
    var name: String
    var label: String
    var face: FaceKey? = nil
    var isYou: Bool = false
    var invited: Bool = false

    static func places(_ seats: [MBBoardSeat]) -> [BoardRoomPlace] {
        let ordered: [MBBoardSeat] = Array(seats.filter { $0.isYou }.prefix(1)) + Array(seats.filter { !$0.isYou }.prefix(2))
        var out: [BoardRoomPlace] = ordered.map { (s: MBBoardSeat) -> BoardRoomPlace in
            BoardRoomPlace(id: s.id, name: s.name, label: (s.isYou ? "You" : s.name) + ", " + BoardRound.roomNote(s), face: s.face, isYou: s.isYou)
        }
        if out.count > 2 { out.swapAt(0, 1) }
        return out
    }
}

struct BoardRoomPicture: View {
    var places: [BoardRoomPlace]
    var locked: Bool = false

    var body: some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        MBArt(.file("moment.board"))
            .frame(maxWidth: .infinity)
            .frame(height: 220)
            .overlay(MB.scrim.opacity(locked ? 1 : 0))
            .overlay(LinearGradient(colors: [look.solid.opacity(0), look.solid], startPoint: .center, endPoint: .bottom))
            .overlay {
                if locked {
                    MBIconView(.lock, size: MB.Icon.l, color: MB.brass)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(MB.scrim))
                }
            }
            .overlay(alignment: .bottom) { if !locked { seats(look) } }
            .clipped()
            .padding(.horizontal, -MB.Space.page)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(locked ? "Boardroom, not open yet" : "Boardroom: " + places.map { (p: BoardRoomPlace) -> String in p.label }.joined(separator: ", "))
    }

    private func seats(_ look: PlayerLook) -> some View {
        HStack(alignment: .bottom, spacing: MB.Space.s) {
            ForEach(places) { (p: BoardRoomPlace) in
                VStack(spacing: MB.Space.xs) {
                    face(p)
                    Text(p.label)
                        .mbText(.caption, color: .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, MB.Space.s)
                        .padding(.vertical, MB.Space.xxs)
                        .background(Capsule().fill(MB.scrim))
                }
                .frame(maxWidth: 130)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.m)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func face(_ p: BoardRoomPlace) -> some View {
        Group {
            if p.isYou {
                MBPortrait(look: ProfileLocal.shared.avatar, mood: nil, size: .l, label: p.name, ring: .none)
            } else if let f = p.face {
                MBPortrait(face: MBArtKey.face(f.string), name: p.name, mood: nil, size: p.invited ? .m : .l, label: p.name, ring: .none)
            } else {
                MBPortrait(look: AvatarLook.generated(for: p.name), mood: nil, size: p.invited ? .m : .l, label: p.name, ring: .none)
            }
        }
    }
}

struct BoardHeadline: View {
    var title: String
    var line: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !line.isEmpty { Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BoardSoleRoom: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    var engine: GameEngine
    var company: Company
    @State private var inviteOpen = false
    @State private var meetingsOpen = false
    @State private var rulesOpen = false
    @State private var mapOpen = false
    @State private var syncedRevision = -1

    var body: some View {
        let sent: [JointVenture.Invite] = engine.jointVenture(companyID: company.id)?.invites.filter { $0.status == "sent" } ?? []
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !store.levelOpen(.jointVentures) {
                locked
            } else if engine.jvStakes(companyID: company.id).count > 1 {
                JointVenturePartnersCard(engine: engine, company: company)
            } else {
                BoardRoomPicture(places: places(sent))
                HStack(alignment: .top, spacing: MB.Space.s) {
                    if let first = sent.first {
                        BoardHeadline(title: "\(first.name) has your invitation.",
                                      line: "\(Figures.percentPoints(first.pct, decimals: 0)) for \(engine.currency(for: company).amount(first.price)). \(ends(first))")
                    } else {
                        BoardHeadline(title: "You decide everything alone.", line: "Invite a friend to own a part. Then you vote together.")
                    }
                    MBRoundButton(icon: .info, label: "How partners work", size: 32) { rulesOpen = true }
                }
                if sent.isEmpty {
                    Button { MBHaptics.play(.tick); inviteOpen = true } label: { Text("Invite a friend").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("jv-invite-first")
                } else {
                    invited(sent)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("empty-partners")
        .navigationDestination(isPresented: $inviteOpen) { JVInvitePage(companyID: company.id).environment(store).environment(online) }
        .navigationDestination(isPresented: $meetingsOpen) { JointVentureMeetingsView(companyID: company.id) }
        .mbSheet(isPresented: $rulesOpen, title: "How partners work", detent: .card) {
            PartnerRulesText()
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .levelLadderPopup(isPresented: $mapOpen, engine: engine)
        .task(id: store.revision) {
            guard syncedRevision != store.revision else { return }
            syncedRevision = store.revision
            JointVentureCoordinator.shared.attach(online.service)
            await JointVentureCoordinator.shared.sync(store)
        }
    }

    private func places(_ sent: [JointVenture.Invite]) -> [BoardRoomPlace] {
        let you = BoardRoomPlace(id: "you", name: "You", label: "You, " + Figures.percentPoints(100, decimals: 0), isYou: true)
        guard let first = sent.first else { return [you] }
        return [BoardRoomPlace(id: "invited", name: first.name, label: "\(first.name), invited", invited: true), you]
    }

    private func ends(_ inv: JointVenture.Invite) -> String {
        if inv.mock { return "Open until \(GameCalendar.dateString(week: inv.expires))." }
        if let ends = inv.endsAt { return "Open until \(JVClock.text(Date(timeIntervalSince1970: ends)))." }
        return "Open for \(RealTimeWords.days(JVRules.inviteRealDays))."
    }

    private func invited(_ sent: [JointVenture.Invite]) -> some View {
        MBRowStack {
            ForEach(Array(sent.dropFirst())) { (inv: JointVenture.Invite) in
                MBRow(title: inv.name, subtitle: "Offered \(Figures.percentPoints(inv.pct, decimals: 0)) for \(engine.currency(for: company).amount(inv.price)). \(ends(inv))",
                      trailing: { MBStatusPill(text: "Invited", state: .live) })
            }
            if sent.count < JVRules.maxPartners {
                Button { MBHaptics.play(.tick); inviteOpen = true } label: {
                    MBRow(title: "Invite another friend", subtitle: "Up to \(JVRules.maxPartners) can join", chevron: true,
                          leading: { MBIconView(.personPlus, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("jv-invite")
            }
            if let first = sent.first {
                Button { MBHaptics.play(.tick); meetingsOpen = true } label: {
                    MBRow(title: "Board votes", subtitle: "Every real Monday, once \(first.name) says yes", chevron: true,
                          leading: { MBIconView(.boardTable, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("jv-meetings")
            }
        }
    }

    @ViewBuilder private var locked: some View {
        let progress: LevelGates.Progress = LevelGates.progress(.jointVentures, engine.state)
        BoardRoomPicture(places: [], locked: true)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            BoardHeadline(title: "Friends can join from level \(LevelGates.level(.jointVentures)).", line: "Then you can own a company together.")
            HStack(alignment: .firstTextBaseline) {
                Text("Level \(PlayerLevel.info(engine.state).level)").mbText(.bodyStrong, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(progress.xpToGo) XP to go").mbText(.caption, color: MB.inkSoft)
            }
            MBProgressBar(fraction: progress.fraction, tint: MB.brass, height: 8)
            Button { MBHaptics.play(.tick); mapOpen = true } label: { Text("See your level map").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("boardroom-level-map")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("level-lock-\(LevelFeature.jointVentures.rawValue)")
    }
}

struct BoardQuietRoom: View {
    @Environment(GameStore.self) private var store
    var engine: GameEngine
    var key: String
    var keys: [String]
    var companies: [Company]
    @State private var moreOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let s = store.summary("boardRoom." + key, { (e: GameEngine) -> BoardRoomSummary in BoardRoomSummary.make(e, key: key) }), !key.isEmpty {
                BoardRoomPicture(places: BoardRoomPlace.places(s.table.seats))
            }
            BoardHeadline(title: "Nothing waits for the board.")
            BoardDecisions(keys: keys, tableKey: key, meetingOpen: .constant(false), part: .past) { EmptyView() }
            BoardReviews(engine: engine, companies: companies, heading: "Next review")
            MBHairline()
            Button { MBHaptics.play(.tick); moreOpen = true } label: {
                MBRow(title: "More", subtitle: "Put to the vote, who sits here", chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("boardroom-more")
        }
        .navigationDestination(isPresented: $moreOpen) { BoardMorePage(keys: keys, tableKey: key).environment(store) }
    }
}

struct BoardMorePage: View {
    var keys: [String]
    var tableKey: String
    @State private var meetingOpen = false

    var body: some View {
        LookPage(title: "More") {
            BoardDecisions(keys: keys, tableKey: tableKey, meetingOpen: $meetingOpen, part: .more) { EmptyView() }
        }
        .navigationDestination(isPresented: $meetingOpen) { BoardMeetingScreen(keys: keys) }
    }
}

struct BoardResultPage: View {
    @Environment(GameStore.self) private var store
    var keys: [String]
    var places: [BoardRoomPlace]
    var voted: Int
    var carried: Int
    var results: [BoardMeetingFlow.Outcome]
    var close: () -> Void

    static func headline(carried: Int, voted: Int) -> String {
        voted == 0 ? "Nothing was left to vote on." : "\(carried) of \(voted) got a yes."
    }

    private var companies: [Company] {
        guard let e = store.engine else { return [] }
        return e.state.companies.filter { (c: Company) -> Bool in
            c.status.isLive && (e.boardKey(companyID: c.id).map { keys.contains($0) } ?? false)
        }
    }

    private var line: String {
        guard voted > 0 else { return "Every question was gone before you sat down. New ones show up in the Boardroom." }
        let manager: String? = store.engine.flatMap { (e: GameEngine) -> String? in
            companies.first.flatMap { (c: Company) -> String? in
                e.ownerCounterparts(companyID: c.id).first { (p: OwnerMeetings.Counterpart) -> Bool in p.position == "manager" }?.name
            }
        }
        let first: String = manager?.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "The meeting is over." : "The meeting is over. \(first) takes it from here."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !places.isEmpty { BoardRoomPicture(places: places) }
            BoardHeadline(title: Self.headline(carried: carried, voted: voted), line: line)
            VStack(spacing: 0) {
                ForEach(results) { (r: BoardMeetingFlow.Outcome) in
                    MBRow(title: r.title, subtitle: "\(Figures.percentPoints(r.yesShare, decimals: 0)) voted for it",
                          leading: { MBIconView(r.carried ? .check : .close, size: MB.Icon.m, color: r.carried ? MB.gain : MB.loss) },
                          trailing: { if r.cost > 0.5 { Text(store.amount(r.cost)).mbText(.rowFigure, color: MB.ink) } })
                }
            }
            if voted == 0, let e = store.engine { BoardReviews(engine: e, companies: companies, showsEmpty: false, heading: "Next review") }
            Button(action: close) { Text("Close").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("board-close")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
