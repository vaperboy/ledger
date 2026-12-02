import SwiftUI

enum OnlineCountry {
    static let codes: [String] = ["NO", "UK", "FR", "SE", "DK", "FI", "DE", "NL", "US", "CA", "ES", "IT", "PL", "IE", "JP", "BR", "IN", "AU", "ZA"]
    static func name(_ code: String) -> String { Locale.current.localizedString(forRegionCode: code == "UK" ? "GB" : code) ?? code }
}

enum ProfileAvatar {
    static let colours: [Color] = [Color(hex: 0xD6B889), Color(hex: 0x86B4A0), Color(hex: 0x7F9BC4), Color(hex: 0xC48CB8),
                                   Color(hex: 0xCF9A6A), Color(hex: 0xA8B88A), Color(hex: 0xC8706A), Color(hex: 0x9A94C4)]
}

extension PlayerProfile {
    func subline(now: Date = Date()) -> String {
        var parts: [String] = countryCode.isEmpty ? [] : [OnlineCountry.name(countryCode)]
        if let l = level { parts.append("Level \(l)") }
        let line: String = statusLine(now: now)
        if !line.isEmpty { parts.append(line) }
        return parts.joined(separator: " · ")
    }

    func isOnline(now: Date) -> Bool {
        guard relation != .you, privacy != .onlyMe else { return false }
        if FriendPresence.shared.isOnline(id, now: now.timeIntervalSince1970) { return true }
        guard let t = lastSeen else { return false }
        return now.timeIntervalSince1970 - t < 150
    }

    func statusLine(now: Date) -> String {
        if isOnline(now: now) { return "Online" }
        let seen: Double? = FriendPresence.shared.lastSeen[id] ?? lastSeen
        guard let t = seen, privacy != .onlyMe else { return "" }
        let s: Double = max(0, now.timeIntervalSince1970 - t)
        if s < 86_400 { return Self.seenText(t, now: now) }
        return Date(timeIntervalSince1970: t).formatted(date: .abbreviated, time: .omitted)
    }

    private static func seenText(_ t: Double, now: Date) -> String {
        let s: Double = max(0, now.timeIntervalSince1970 - t)
        if s < 150 { return "Online" }
        if s < 3_600 { return "Active \(Int(s / 60)) min ago" }
        if s < 86_400 { return "Active \(Int(s / 3_600)) h ago" }
        return "Active \(Int(s / 86_400)) d ago"
    }
}

struct PlayerRow<Trailing: View>: View {
    var player: PlayerProfile
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { (ctx: TimelineViewDefaultContext) in
            content(now: ctx.date)
        }
    }

    private func content(now: Date) -> some View {
        HStack(spacing: MB.Space.m) {
            ZStack(alignment: .bottomTrailing) {
                if player.relation != .you, PlayerLookArt.backdrop(player.avatarLook) != nil {
                    PlayerBackdropTile(name: player.displayName, colour: player.avatarColour, look: player.avatarLook, size: 40)
                } else {
                    PlayerAvatar(player: player, size: 40)
                }
                if player.isOnline(now: now) {
                    Circle().fill(MB.gain).frame(width: 8, height: 8)
                        .mbLivePulse(true)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(player.displayName).mbText(.name).lineLimit(1)
                Text(player.subline(now: now)).mbText(.caption).lineLimit(1)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: MB.Space.s)
            trailing()
        }
        .padding(.vertical, MB.Space.s).frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

struct OnlineLine: View {
    var glyph: String
    var title: String
    var note: String = ""
    var value: String = ""
    var tint: Color = MB.brass
    var chevron = false

    var body: some View {
        HStack(spacing: MB.Space.m) {
            MBGlyphView(glyph: glyph, tint: tint)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                if !note.isEmpty { Text(note).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: MB.Space.s)
            if !value.isEmpty { Text(value).mbText(.body, color: MB.inkSoft) }
            if chevron { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.s).frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct OnlineGroup<Content: View>: View {
    var title: String
    var footer: String = ""
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !title.isEmpty { Text(title).mbText(.cardTitle).padding(.horizontal, MB.Space.xs) }
            VStack(alignment: .leading, spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.l)
                .mbCard(lift: .flat)
            if !footer.isEmpty {
                Text(footer).mbText(.caption).padding(.horizontal, MB.Space.xs).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

enum HallOfFameBadge {
    static let name = "Hall of Fame"
}

struct HallOfFameMark: View {
    var body: some View {
        MBIconView(.trophy, size: MB.Icon.s, color: MB.brassHi)
            .shadow(color: MB.glowHot, radius: 6)
            .accessibilityLabel(HallOfFameBadge.name)
            .accessibilityIdentifier("hall-of-fame-mark")
    }
}

struct OnlineCompanyList: View {
    var companies: [OnlineCompany]

    var body: some View {
        ForEach(Array(companies.enumerated()), id: \.element.id) { (i: Int, c: OnlineCompany) in
            VStack(alignment: .leading, spacing: 0) {
                if i > 0 { Divider().overlay(MB.hair) }
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(c.name).mbText(.name).lineLimit(2)
                        Text(c.trade + " · " + c.city + ", " + OnlineCountry.name(c.countryCode)).mbText(.caption).lineLimit(2)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBStatusPill(text: c.health.title, state: Self.state(c.health))
                }
                .padding(.vertical, MB.Space.s).frame(minHeight: 52)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private static func state(_ h: OnlineCompanyHealth) -> MBStatusPill.State {
        switch h {
        case .thriving, .growing: return .ok
        case .steady, .new: return .closed
        case .struggling: return .bad
        }
    }
}

struct InviteAcceptCard: View {
    @Environment(OnlineSession.self) private var online
    @Environment(GameStore.self) private var store
    @State private var found: PlayerProfile?
    @State private var message = ""
    @State private var working = false

    var body: some View {
        Group {
            if let code = online.pendingInvite {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    if !online.isSignedIn {
                        OnlineLine(glyph: MBGlyph.person, title: "Go online to accept", note: "Invite code " + code)
                    } else if let p = found {
                        PlayerRow(player: p) { EmptyView() }
                        Button("Add " + p.displayName) { Task { await add(p) } }
                            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                            .environment(\.mbButtonLoading, working)
                            .disabled(working)
                            .accessibilityIdentifier("invite-accept")
                    } else if message.isEmpty {
                        MBSkeletonCard(kind: .strip)
                    }
                    if !message.isEmpty { Text(message).mbText(.caption, color: MB.loss) }
                    Button("Not now") { online.dismissInvite() }
                        .buttonStyle(MBQuietButtonStyle())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.l)
                .mbCard()
                .task(id: code + (online.isSignedIn ? "+" : "-")) { await lookUp(code) }
            }
        }
        .transition(.opacity.combined(with: .offset(y: 24)))
        .animation(MBMotion.exit, value: online.pendingInvite)
    }

    private func lookUp(_ code: String) async {
        guard online.isSignedIn else { found = nil; return }
        message = ""
        do {
            found = try await online.service.profile(code: code)
        } catch {
            found = nil
            message = (error as? LocalizedError)?.errorDescription ?? "That invite did not work."
        }
    }

    private func add(_ p: PlayerProfile) async {
        working = true
        defer { working = false }
        do {
            try await online.service.sendFriendRequest(to: p.id)
            store.tell("", "Request sent to \(p.displayName).", tone: "good")
            online.dismissInvite()
        } catch OnlineError.alreadyFriends {
            online.dismissInvite()
        } catch OnlineError.requestPending {
            online.dismissInvite()
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? "Could not send the request. Try again."
        }
    }
}
