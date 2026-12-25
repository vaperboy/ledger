import SwiftUI
import Simulation

enum OnlineCountry {
    static let codes: [String] = ["NO", "UK", "FR", "SE", "DK", "FI", "DE", "NL", "US", "CA", "ES", "IT", "PL", "IE", "JP", "BR", "IN", "AU", "ZA"]
    static func name(_ code: String) -> String { Locale.current.localizedString(forRegionCode: code == "UK" ? "GB" : code) ?? code }
}

extension PlayerProfile {
    @MainActor func subline(now: Date = Date()) -> String {
        var parts: [String] = countryCode.isEmpty ? [] : [OnlineCountry.name(countryCode)]
        if let l = level { parts.append("Level \(l)") }
        let line: String = statusLine(now: now)
        if !line.isEmpty { parts.append(line) }
        return parts.joined(separator: " · ")
    }

    @MainActor func isOnline(now: Date) -> Bool {
        guard relation != .you, privacy != .onlyMe else { return false }
        if FriendPresenceWatch.shared.isOnline(id, now: now.timeIntervalSince1970) { return true }
        guard let t = lastSeen else { return false }
        return now.timeIntervalSince1970 - t < 150
    }

    @MainActor func statusLine(now: Date) -> String {
        if isOnline(now: now) { return "Online" }
        let seen: Double? = FriendPresenceWatch.shared.lastSeen[id] ?? lastSeen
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
            .mbGlow(MB.glowHot, radius: 6)
            .accessibilityLabel(HallOfFameBadge.name)
            .accessibilityIdentifier("hall-of-fame-mark")
    }
}

struct OnlineCompanyList: View {
    var companies: [OnlineCompany]
    var looks: [CompanyLookShare] = []

    var body: some View {
        ForEach(Array(companies.enumerated()), id: \.element.id) { (i: Int, c: OnlineCompany) in
            VStack(alignment: .leading, spacing: 0) {
                if i > 0 { Divider().overlay(MB.hair) }
                if let look = looks.first(where: { (l: CompanyLookShare) -> Bool in l.id == c.id }) {
                    CompanySign(name: c.name, logoID: look.logo, tradeID: look.trade, hue: look.hue, mark: look.mark, style: look.signStyle, lettering: look.signLettering)
                        .padding(.top, MB.Space.s)
                }
                CompanyRow(identity: CompanyIdentity.make(c, ownerName: ""),
                           detail: c.trade + " \u{00B7} " + c.city + ", " + OnlineCountry.name(c.countryCode)) { EmptyView() }
            }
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
            if let invite = online.pendingInvite {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    if !online.isSignedIn {
                        OnlineLine(glyph: MBGlyph.person, title: "Go online to accept", note: "A friend invited you")
                    } else if let p = found {
                        PlayerProfileRow(player: p) { EmptyView() }
                        switch p.relation {
                        case .none, .requestReceived:
                            Button("Add " + p.displayName) { Task { await add(p) } }
                                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                                .environment(\.mbButtonLoading, working)
                                .disabled(working)
                                .accessibilityIdentifier("invite-accept")
                        case .friend: Text("You are already friends.").mbText(.caption, color: MB.inkSoft)
                        case .requestSent: Text("Friend request sent.").mbText(.caption, color: MB.inkSoft)
                        case .you: Text("This is your own link.").mbText(.caption, color: MB.inkSoft)
                        case .blocked: Text("This player is blocked.").mbText(.caption, color: MB.inkSoft)
                        }
                    } else if message.isEmpty {
                        MBSkeletonCard(kind: .strip)
                    }
                    if !message.isEmpty { Text(message).mbText(.caption, color: MB.loss) }
                    Button("Not now") { online.dismissInvite() }
                        .buttonStyle(MBQuietButtonStyle())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .task(id: invite + (online.isSignedIn ? "+" : "-")) { await lookUp(invite) }
            }
        }
        .transition(.opacity.combined(with: .offset(y: 24)))
        .animation(MBMotion.exit, value: online.pendingInvite)
    }

    private func lookUp(_ invite: String) async {
        guard online.isSignedIn else { found = nil; return }
        message = ""
        found = nil
        do {
            if let token = InviteLink.token(invite) {
                found = try await online.service.profile(inviteToken: token)
            } else {
                found = try await online.service.profile(code: invite)
            }
        } catch OnlineError.notFound {
            message = "This invite link no longer works."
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
