import SwiftUI
import GameCore
import Simulation

struct SettingsView: View {
    var embedded = false
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var local = ProfileLocal.shared
    @State private var reminderHour: Int = PushAlerts.reminderHour
    @State private var pushOn: Set<PushCategory> = Set(PushAlerts.enabledCategories)
    @State private var askStep = ConfirmThreshold.step
    @State private var pending: PendingAction?
    @State private var showAdmin = false
    @State private var feedback: FeedbackModel?
    private let feedbackAccess = FeedbackAccess.shared
    @Environment(\.openURL) private var openURL
    @State private var showAcknowledgements = false
    @State private var acknowledgements = ""
    @State private var showWhatsNew = false

    var body: some View {
        Group {
            if embedded {
                MBScroll { cards }
            } else {
                MBScroll { cards }
                    .mbScreen(title: "Settings", accent: PhoneApp.settings.mbAccent, showsBack: true)
            }
        }
        .onChange(of: askStep) { _, v in
            ConfirmThreshold.step = v
            store.saved("asking before spending: " + askLabel(v).lowercased())
        }
        .mbConfirm($pending)
        .navigationDestination(isPresented: $showAdmin) { AdminAccessView() }
        .mbSheet(item: $feedback, title: { _ in "Send feedback" }, detent: .full) { (m: FeedbackModel) in
            FeedbackSheet(model: m, onSent: { store.tell("", "Feedback sent. Thank you.", tone: "good") })
        }
        .mbSheet(isPresented: $showAcknowledgements, title: "Acknowledgements", detent: .full) {
            ScrollView { Text(acknowledgements).mbText(.body, color: MB.ink).padding(MB.Space.l) }
        }
        .mbSheet(isPresented: $showWhatsNew, title: "What's new", detent: .full) { WhatsNewHistory() }
        .task(id: online.isSignedIn) {
            if online.isSignedIn { await feedbackAccess.refresh(using: online.service) } else { feedbackAccess.reset() }
        }
        .task {
            if let url = Bundle.main.url(forResource: "OFL-PlusJakartaSans", withExtension: "txt"),
               let text = try? String(contentsOf: url, encoding: .utf8) { acknowledgements = text }
        }
    }

    @ViewBuilder private var cards: some View {
        let hasGame: Bool = store.engine != nil
        AccountSettingsGroup().mbStagger(0)
        if hasGame && !embedded { profileCard.mbStagger(1) }
        if !hasGame { WardrobeSettingsPart().mbStagger(2) }
        if hasGame { askCard.mbStagger(4) }
        alertsCard.mbStagger(5)
        if hasGame { tutorialCard.mbStagger(6) }
        whatsNewCard.mbStagger(7)
        proCard.mbStagger(8)
        supportCard.mbStagger(10)
        if feedbackAccess.canSend { feedbackCard.mbStagger(10) }
        acknowledgementsCard.mbStagger(11)
        gameCard.mbStagger(12)
        DeleteAccountGroup().mbStagger(13)
    }

    private func head(_ icon: MBIcon, _ title: String, _ caption: String) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(icon, size: 18, color: PhoneApp.settings.mbAccent.color)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.cardTitle, color: MB.ink)
                Text(caption).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) { content() }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
    }

    private var profileCard: some View {
        Button { store.openProfile() } label: {
            HStack(spacing: MB.Space.m) {
                AvatarHead(look: local.avatar, size: 44)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(playerName).mbText(.cardTitle, color: MB.ink)
                    Text("Look, friend code and privacy").mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-profile")
    }

    private var askCard: some View {
        card {
            head(.coin, "Ask before spending", "Spends under this amount go through without asking.")
            WrapRow(spacing: MB.Space.s) {
                ForEach(Array(ConfirmThreshold.sizes.indices), id: \.self) { (i: Int) in
                    MBChip(title: askLabel(i), isSelected: askStep == i) { askStep = i }
                        .accessibilityIdentifier("ask-step-\(i)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var alertsCard: some View {
        card {
            head(.bell, "Reminders and alerts", "At most 3 a day, none from 22:00 to 08:00. Alerts need notifications allowed for Ledger in iOS Settings.")
            ForEach(PushCategory.allCases) { (c: PushCategory) in
                MBRow(title: c.title, subtitle: c.detail) { MBSwitch(isOn: pushBinding(c), label: c.title) }
                if c == .daily && pushOn.contains(c) { reminderHours }
            }
        }
    }

    private var reminderHours: some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(PushPlanner.reminderHours, id: \.self) { (hour: Int) in
                MBChip(title: String(format: "%02d:00", hour), isSelected: reminderHour == hour) {
                    reminderHour = hour
                    PushAlerts.reminderHour = hour
                    store.saved("daily reminder at \(hour):00")
                }
                .accessibilityIdentifier("reminder-hour-\(hour)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pushBinding(_ c: PushCategory) -> Binding<Bool> {
        Binding<Bool>(get: { pushOn.contains(c) }, set: { (v: Bool) in
            if v { pushOn.insert(c) } else { pushOn.remove(c) }
            PushAlerts.setEnabled(c, v)
            if v && Reminders.promptsAllowed { Reminders.requestPermission() }
            store.saved(c.title.lowercased() + " alerts " + (v ? "on" : "off"))
            Task { await PushAlerts.sync(service: online.service, signedIn: online.isSignedIn) }
        })
    }

    private var tutorialCard: some View {
        card {
            head(.info, "Tutorial", "\(Tutorial.stepCount) short steps on your own company: price, stock, hiring, equipment and your first day.")
            Button("Replay the tutorial") { askReplay() }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("settings-replay-tutorial")
        }
    }

    private func askReplay() {
        pending = PendingAction(title: "Replay the tutorial?", message: "The steps start again from the first one. Nothing in your game changes.",
                                button: "Replay") {
            store.tutorialReplay()
            store.show("The tutorial starts again.", tone: "good")
        }
    }

    private var playerName: String {
        local.shown(store.engine?.state.player.name ?? "")
    }

    private var proCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Your plan").mbText(.overline, color: MB.brassHi)
                    Text(planName).mbText(.cardTitle, color: MB.inkBright)
                    if let end = ent.plusRenews {
                        Text("Renews " + end.formatted(date: .abbreviated, time: .omitted)).mbText(.caption, color: MB.ink)
                    }
                    Text(passLine).mbText(.caption, color: MB.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("settings-pass-line")
                }
                Spacer(minLength: MB.Space.s)
                if ent.isPlus {
                    Button("Manage") { Task { await ent.manageSubscription() } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: true))
                } else {
                    Button("See plans") { ent.paywall = PaywallRequest(title: "Ledger Pro", feature: nil) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small, onGold: true))
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .mbFeatureCard()
            #if DEBUG
            Button("Debug plan: " + ent.debugMode.rawValue) { cycleDebugPlan() }
                .buttonStyle(MBQuietButtonStyle())
            #endif
        }
    }

    private var passLine: String {
        SeasonModel.shared.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder) ? "Season Pass premium track: open" : "Season Pass premium track: not included"
    }

    private var planName: String {
        if ent.isPlus { return "Plus" }
        if ent.isFounder { return "Founder" }
        if ent.ownsPro { return "Pro" }
        return ent.hasPass ? "Pro for a day" : "Free"
    }

    #if DEBUG
    private func cycleDebugPlan() {
        let all = Entitlements.DebugMode.allCases
        let next: Int = ((all.firstIndex(of: ent.debugMode) ?? 0) + 1) % all.count
        ent.setDebug(all[next])
    }
    #endif

    private var supportCard: some View {
        Button { openURL(LedgerLinks.support) } label: {
            HStack(spacing: MB.Space.m) {
                head(.info, "Support", "Questions, problems and account help.")
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-support")
    }

    private var feedbackCard: some View {
        Button {
            feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(), screenshot: FeedbackScreenMemory.shared.take())
        } label: {
            HStack(spacing: MB.Space.m) {
                head(.edit, "Send feedback", "Report a bug or share an idea. We read every message.")
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-feedback")
    }

    private var whatsNewCard: some View {
        Button { showWhatsNew = true } label: {
            HStack(spacing: MB.Space.m) {
                head(.newspaper, "What's new", "What changed in each update.")
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-whats-new")
    }

    private var acknowledgementsCard: some View {
        Button { showAcknowledgements = true } label: {
            HStack(spacing: MB.Space.m) {
                head(.document, "Acknowledgements", "Plus Jakarta Sans, SIL Open Font License 1.1.")
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var gameCard: some View {
        VStack(spacing: MB.Space.m) {
            if store.engine != nil || online.isSignedIn {
                Button(leaveTitle) { askLeave() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("settings-sign-out")
                if store.engine != nil { Text("Saved first").mbText(.caption, color: MB.inkSoft) }
            }
            Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                .mbText(.micro, color: MB.inkFaint)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(count: 5) { if TestHooks.galleryAllowed && !embedded { MBHaptics.play(.tick); store.push(.gallery) } }
                .onLongPressGesture(minimumDuration: 1.5) { if !embedded { MBHaptics.play(.tick); showAdmin = true } }
        }
    }

    private var leaveTitle: String {
        if !online.isSignedIn { return "Back to the start menu" }
        return store.engine != nil ? "Sign out and back to the start menu" : "Sign out"
    }

    private func askLeave() {
        let signedIn: Bool = online.isSignedIn
        let inGame: Bool = store.engine != nil
        if !signedIn { Task { await store.quitToMenu() }; return }
        pending = PendingAction.online(title: "Sign out?",
                                       effect: inGame ? "you become a guest on this device and return to the start menu. Your game is saved first and stays on this device."
                                                      : "you become a guest on this device. Your game stays; your profile and progress wait for you to sign in again.",
                                       button: "Sign out", tone: .info, icon: "rectangle.portrait.and.arrow.right") {
            Task {
                await online.signOut()
                if inGame { await store.quitToMenu() }
            }
        }
    }

    private func askLabel(_ step: Int) -> String {
        guard step > 0, let cur = store.engine?.homeCurrency else { return "Always ask" }
        return cur.compact(ConfirmThreshold.limit(step: step, currency: cur))
    }
}
