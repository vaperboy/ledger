import SwiftUI
import GameCore
import OnlineLogic
import Businesses
import Simulation

extension MBTalkRouter {
    static func friendParty(_ f: PlayerProfile) -> MBTalkParty {
        MBTalkParty(name: f.displayName, role: "Friend", player: MBTalkPlayer(colour: f.avatarColour, seed: f.displayName, look: f.avatarLook))
    }

    static func spoken(_ thread: [MBChatMessage], by party: MBTalkParty) -> [MBChatMessage] {
        thread.map { (m: MBChatMessage) -> MBChatMessage in
            var line: MBChatMessage = m
            if line.kind == .theirs { line.sender = party }
            return line
        }
    }

    static func friendTalk(_ f: PlayerProfile, thread: [MBChatMessage]) -> MBTalk {
        MBTalk(id: "friend.\(f.id)", kind: .friend, party: friendParty(f), title: f.displayName,
               status: .needsAnswer, messages: spoken(thread, by: friendParty(f)), options: [],
               allowsFreeText: true)
    }
}

struct FriendsScreen: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(MBEventCenter.self) private var events
    @State private var overview: FriendsOverview?
    @State private var query = ""
    @State private var results: [PlayerProfile] = []
    @State private var searching = false
    @State private var failure: String?
    @State private var chat: PlayerProfile?
    @State private var safety: PlayerProfile?
    @State private var loadFailure: String?
    @State private var updated: Date?
    @State private var thread: ServerChatThread?
    @State private var friendsKnown: Set<String> = []
    @State private var inviting = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        if online.needsApple || online.isGuest { SignInFirst() } else { page }
    }

    private var page: some View {
        MBScroll {
            if online.isSignedIn && !online.awaitingAdultConfirmation { signedIn } else { AccountSettingsGroup() }
        }
        .peoplePage(title: "Friends") { PeopleHeader(title: "Friends") }
        .navigationDestination(item: $chat) { (f: PlayerProfile) in chatScreen(f) }
        .mbSheet(isPresented: $inviting, title: "Invite a friend", detent: .page) { FriendInviteSheet(service: online.service) }
        .task(id: online.isSignedIn) { await reload() }
        .task(id: online.accountID) { await watchLive() }
        .task(id: online.accountID) { if let me = online.accountID { ChatUnreadCounts.shared.start(accountID: me) } }
        .task(id: query) { await search() }
        .onAppear { FriendPresenceWatch.shared.begin() }
        .onDisappear { FriendPresenceWatch.shared.end() }
    }

    @ViewBuilder private var signedIn: some View {
        searchGroup.profileRise(0)
        OnlineScreenBody(phase: phase, skeleton: .fit, skeletonCount: 5, retry: { Task { await reload() } }) { (o: FriendsOverview) in
            VStack(spacing: MB.Space.l) {
                if !o.incoming.isEmpty { incomingGroup(o.incoming) }
                if !o.outgoing.isEmpty { outgoingGroup(o.outgoing) }
                friendsGroup(o.friends).profileRise(1)
                FriendPlayGroups(friends: o.friends).profileRise(2)
            }
        }
        .mbOnline(updated: updated) { await reload() }
        if overview != nil, let failure { Text(failure).mbText(.caption, color: MB.loss).frame(maxWidth: .infinity) }
    }

    private var phase: OnlineScreenPhase<FriendsOverview> {
        if let o = overview {
            if let loadFailure { return .failed(loadFailure, stale: o, updated: updated) }
            return .ready(o, updated: updated ?? Date())
        }
        if let loadFailure { return .failed(loadFailure, stale: nil, updated: nil) }
        return .loading
    }

    private var searchGroup: some View {
        OnlineGroup(title: "Find a player") {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBField(text: $query, placeholder: "Name or profile code")
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($searchFocused)
                    .accessibilityIdentifier("friends-search")
                if searching {
                    MBSkeletonCard(kind: .strip)
                    MBSkeletonCard(kind: .strip)
                } else if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if results.isEmpty {
                        Text("Nobody found.").mbText(.body, color: MB.inkSoft)
                    } else {
                        MBRowStack(inset: 0) {
                            ForEach(results) { (p: PlayerProfile) in resultRow(p) }
                        }
                    }
                }
                if let mine = online.profile {
                    HStack(spacing: MB.Space.m) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text("Your code").mbText(.caption, color: MB.inkSoft)
                            Text(mine.code).mbText(.rowFigure).monospacedDigit()
                        }
                        Spacer(minLength: MB.Space.s)
                        Button("Invite") { inviting = true }
                            .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                            .accessibilityIdentifier("friends-invite")
                    }
                    .frame(minHeight: MB.Space.row)
                }
            }
        }
    }

    private func profileLink(_ p: PlayerProfile, status: @escaping (Date) -> String) -> some View {
        NavigationLink { PlayerProfileView(playerID: p.id, preset: p) } label: {
            PlayerProfileRow(player: p, status: status) { EmptyView() }
        }
        .buttonStyle(.plain)
    }

    private func resultRow(_ p: PlayerProfile) -> some View {
        HStack(spacing: MB.Space.s) {
            profileLink(p) { (now: Date) -> String in p.subline(now: now) }
            relationTag(p)
        }
    }

    @ViewBuilder private func relationTag(_ p: PlayerProfile) -> some View {
        switch p.relation {
        case .none:
            if OnlineActions.shared.isPending(scope: "friend:\(p.id)") {
                MBStatusPill(text: "Requested", state: .closed)
            } else {
                Button("Add") { sendRequest(p) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("friends-add-\(p.id)")
            }
        case .friend: MBStatusPill(text: "Friend", state: .ok)
        case .requestSent: MBStatusPill(text: "Requested", state: .closed)
        case .requestReceived: MBStatusPill(text: "Wants to be friends", state: .live)
        case .blocked, .you: EmptyView()
        }
    }

    private func incomingGroup(_ list: [FriendRequest]) -> some View {
        OnlineGroup(title: "Requests") {
            MBRowStack(inset: 0) {
                ForEach(list) { (r: FriendRequest) in
                    HStack(spacing: MB.Space.s) {
                        profileLink(r.player) { (_: Date) -> String in "Wants to be friends" }
                        Button("Accept") { accept(r) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                            .accessibilityIdentifier("friends-accept-\(r.player.id)")
                        MBRoundButton(icon: .close, label: "Decline", size: 36) {
                            let service: any OnlineService = online.service
                            let id: String = r.player.id
                            dropRequest(r) { try await service.declineFriendRequest(from: id) }
                        }
                        .accessibilityIdentifier("friends-decline-\(r.player.id)")
                    }
                    .transition(.opacity)
                }
            }
        }
        .animation(MBMotion.exit, value: list.map { (r: FriendRequest) -> String in r.id })
    }

    private func outgoingGroup(_ list: [FriendRequest]) -> some View {
        OnlineGroup(title: "Sent") {
            MBRowStack(inset: 0) {
                ForEach(list) { (r: FriendRequest) in
                    HStack(spacing: MB.Space.s) {
                        profileLink(r.player) { (_: Date) -> String in "Waiting for an answer" }
                        Button("Cancel") {
                            let service: any OnlineService = online.service
                            let id: String = r.player.id
                            dropRequest(r) { try await service.cancelFriendRequest(to: id) }
                        }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    }
                }
            }
        }
    }

    private func friendsGroup(_ list: [PlayerProfile]) -> some View {
        OnlineGroup(title: "Friends") {
            if list.isEmpty {
                FriendsEmptyRow { searchFocused = true }
            } else {
                MBRowStack(inset: 0) {
                    ForEach(list) { (p: PlayerProfile) in friendRow(p) }
                }
                .animation(MBMotion.enter, value: list.map { (p: PlayerProfile) -> String in p.id })
            }
        }
    }

    private func friendRow(_ p: PlayerProfile) -> some View {
        HStack(spacing: MB.Space.s) {
            profileLink(p) { (now: Date) -> String in friendStatus(p, now: now) }
                .accessibilityIdentifier("friends-row-\(p.id)")
            Button("Message") { openChat(p) }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .overlay(alignment: .topTrailing) { unreadBadge(p) }
                .accessibilityValue(unread(p) > 0 ? "\(unread(p)) unread" : "")
                .accessibilityIdentifier("friends-message-\(p.id)")
        }
        .transition(.opacity)
    }

    private func unread(_ p: PlayerProfile) -> Int {
        online.accountID.map { (me: String) -> Int in ChatUnreadCounts.shared.count(.friend(me, p.id)) } ?? 0
    }

    @ViewBuilder private func unreadBadge(_ p: PlayerProfile) -> some View {
        let n: Int = unread(p)
        if n > 0 { MBBadge(count: n).offset(x: MB.Space.xs, y: -MB.Space.xs).allowsHitTesting(false) }
    }

    private func friendStatus(_ p: PlayerProfile, now: Date) -> String {
        [p.statusLine(now: now), companyLine(p)].filter { (t: String) -> Bool in !t.isEmpty }.joined(separator: " \u{00B7} ")
    }

    private func companyLine(_ p: PlayerProfile) -> String {
        guard let n = p.companyCount else { return "" }
        return n == 1 ? "1 company" : "\(n) companies"
    }

    private func openChat(_ p: PlayerProfile) {
        if let me = online.accountID { thread = ServerChatThread(thread: .friend(me, p.id), me: me, other: p.id, otherName: p.displayName, party: MBTalkRouter.friendParty(p)) }
        chat = p
    }

    private func chatScreen(_ f: PlayerProfile) -> some View {
        let talk: MBTalk = MBTalkRouter.friendTalk(f, thread: thread?.shown ?? [])
        let live: MBTalk? = thread.map { (t: ServerChatThread) -> MBTalk in MBTalkRouter.friendTalk(f, thread: t.shown) }
        return TalkScreen(talk: talk, branch: TalkBranch(sendText: { (text: String, id: String) in Task { await thread?.send(text, id: id) } },
                                                         retry: { (id: String) in Task { await thread?.retry(id) } },
                                                         report: { safety = f }), live: live)
            .id(f.id)
            .onAppear { thread?.open() }
            .onDisappear { thread?.close() }
            .navigationDestination(item: $safety) { (p: PlayerProfile) in PlayerProfileView(playerID: p.id, preset: p) }
    }

    private func reload() async {
        guard online.isSignedIn else { overview = nil; return }
        do {
            overview = try await online.service.friends()
            updated = Date()
            loadFailure = nil
        } catch {
            loadFailure = "Could not load friends. Check your connection and try again."
        }
    }

    private func search() async {
        let q: String = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard online.isSignedIn, !q.isEmpty else { results = []; searching = false; return }
        searching = true
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled else { return }
        do { results = try await online.service.searchPlayers(query: q); failure = nil } catch { if !Task.isCancelled { failure = OnlineWords.friendly(error) } }
        if !Task.isCancelled { searching = false }
    }

    private func sendRequest(_ p: PlayerProfile) {
        MBHaptics.play(.tick)
        let spec = WriteSpec(op: "send_friend_request", args: ["target": .string(p.id)], label: "Friend request to \(p.displayName)",
                             scope: "friend:\(p.id)", overlay: .mark("requested"))
        Task { _ = await OnlineActions.shared.perform(spec) }
    }

    private func accept(_ r: FriendRequest) {
        guard let o = overview else { return }
        let before: FriendsOverview = o
        let spec = WriteSpec(op: "accept_friend_request", args: ["from": .string(r.player.id)], label: "Friend request from \(r.player.displayName)",
                             scope: "friend:\(r.player.id)", overlay: .insert)
        Task {
            let result: WriteResult = await OnlineActions.shared.perform(spec, apply: {
                withAnimation(MBMotion.exit) {
                    overview?.incoming.removeAll { (q: FriendRequest) -> Bool in q.id == r.id }
                    var p: PlayerProfile = r.player
                    p.relation = .friend
                    overview?.friends.insert(p, at: 0)
                }
            }, undo: { withAnimation(MBMotion.exit) { overview = before } })
            if case .done = result { announceFriend(r.player) }
        }
    }

    private func dropRequest(_ r: FriendRequest, call: @escaping @Sendable () async throws -> Void) {
        guard let o = overview else { return }
        let before: FriendsOverview = o
        let spec = WriteSpec(op: "drop_friend_request", args: ["p_player": .string(r.player.id)], label: "Friend request",
                             scope: "friend:\(r.player.id)", overlay: .remove, expect: nil,
                             call: { () async throws -> JSONValue in
                                 try await call()
                                 return .null
                             })
        Task {
            _ = await OnlineActions.shared.perform(spec, apply: {
                withAnimation(MBMotion.exit) {
                    overview?.incoming.removeAll { (q: FriendRequest) -> Bool in q.id == r.id }
                    overview?.outgoing.removeAll { (q: FriendRequest) -> Bool in q.id == r.id }
                }
            }, undo: { withAnimation(MBMotion.exit) { overview = before } })
        }
    }

    private func announceFriend(_ p: PlayerProfile) {
        guard !friendsKnown.contains(p.id) else { return }
        friendsKnown.insert(p.id)
        events.post(MBEvent(id: "friend.\(p.id)", level: .toast, family: .personJoins, title: "",
                            text: "You and \(p.displayName) are friends.", feel: .personJoin, sound: .personJoin))
    }

    private func watchLive() async {
        guard let id = online.accountID else { return }
        let ticket: LiveTicket = OnlineLive.shared.subscribe([.user(id)], screen: .other, owner: "friends") { (e: LiveEvent) in
            guard e.kind == "friends" || e.isReset else { return }
            Task { await pulse() }
        }
        defer { OnlineLive.shared.unsubscribe(ticket) }
        while !Task.isCancelled { try? await Task.sleep(nanoseconds: 3_600_000_000_000) }
    }

    private func pulse() async {
        let had: Set<String> = Set((overview?.friends ?? []).map { (p: PlayerProfile) -> String in p.id })
        let first: Bool = overview == nil
        await reload()
        guard !first else { return }
        for p in overview?.friends ?? [] where !had.contains(p.id) { announceFriend(p) }
    }
}

struct FriendsEmptyRow: View {
    var find: () -> Void

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Text("No friends yet.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Button("Find a player", action: find)
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
        }
        .frame(minHeight: MB.Space.touch)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("empty-friends")
    }
}
