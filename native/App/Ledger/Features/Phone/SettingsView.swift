import SwiftUI
import GameCore
import Simulation

struct SettingsView: View {
    var embedded = false
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var local = ProfileLocal.shared
    @State private var haptics = MBHaptics.enabled
    @State private var sounds = MBSound.enabled
    @State private var volume = MBSound.volume
    @State private var reminders: Bool = Reminders.enabled
    @State private var pushOn: Set<PushCategory> = Set(PushAlerts.enabledCategories)
    @State private var askStep = ConfirmThreshold.step
    @State private var pending: PendingAction?
    @State private var showAdmin = false
    @State private var showRedeem = false
    @Environment(\.openURL) private var openURL
    @State private var showAcknowledgements = false
    @State private var acknowledgements = ""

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
        .onChange(of: haptics) { _, v in
            MBHaptics.enabled = v
            if v { MBHaptics.play(.pressMain) }
            store.saved("haptic feedback " + (v ? "on" : "off"))
        }
        .onChange(of: sounds) { _, v in
            MBSound.enabled = v
            if v { MBSound.play(.reward) }
            store.saved("sounds " + (v ? "on" : "off"))
        }
        .onChange(of: volume) { _, v in
            MBSound.volume = v
            MBSound.play(.coinIn(.m))
        }
        .onChange(of: reminders) { _, v in
            Reminders.enabled = v
            if v { MBSound.play(.toast) }
            store.saved("reminders " + (v ? "on" : "off"))
        }
        .mbConfirm($pending)
        .navigationDestination(isPresented: $showAdmin) { AdminAccessView() }
        .mbSheet(isPresented: $showRedeem, title: "Redeem code", detent: .fit) {
            RedeemCodeCard(onGift: { (reward: ServerGiftReward) in
                showRedeem = false
                StorePurchase.afterPopup { store.showRewards("Gift received", reward.unlockables) }
            })
        }
        .mbSheet(isPresented: $showAcknowledgements, title: "Acknowledgements", detent: .full) {
            ScrollView { Text(acknowledgements).mbText(.body, color: MB.ink).padding(MB.Space.l) }
        }
        .task {
            if let url = Bundle.main.url(forResource: "OFL-PlusJakartaSans", withExtension: "txt"),
               let text = try? String(contentsOf: url, encoding: .utf8) { acknowledgements = text }
        }
    }

    @ViewBuilder private var cards: some View {
        let hasGame: Bool = store.engine != nil
        AccountSettingsGroup().mbStagger(0)
        if hasGame { profileCard.mbStagger(1) }
        soundsCard.mbStagger(2)
        hapticsCard.mbStagger(3)
        if hasGame { askCard.mbStagger(4) }
        alertsCard.mbStagger(5)
        if hasGame { tutorialCard.mbStagger(6) }
        if hasGame && !embedded { savesCard.mbStagger(7) }
        proCard.mbStagger(8)
        redeemCard.mbStagger(9)
        supportCard.mbStagger(10)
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

    private var soundsCard: some View {
        card {
            HStack(spacing: MB.Space.m) {
                head(.sound, "Sounds", "Silent when the ringer is off.")
                MBSwitch(isOn: $sounds, label: "Sounds").accessibilityIdentifier("settings-sounds")
            }
            if sounds {
                HStack(spacing: MB.Space.m) {
                    Text("Volume").mbText(.micro, color: MB.inkSoft)
                    MBSlider(value: $volume, range: 0...1, step: 0.1, marks: [], label: "Volume")
                    Text("\(Int((volume * 100).rounded()))%").mbText(.smallFigure, color: MB.ink)
                        .frame(minWidth: 44, alignment: .trailing)
                }
            }
        }
    }

    private var hapticsCard: some View {
        card {
            HStack(spacing: MB.Space.m) {
                head(.haptic, "Haptics", "Feel taps, money and events.")
                MBSwitch(isOn: $haptics, label: "Haptics").accessibilityIdentifier("settings-haptics")
            }
        }
    }

    private var askCard: some View {
        card {
            head(.coin, "Ask before spending", "Spends under this amount go through without asking.")
            MBSegmented(selection: $askStep, items: Array(ConfirmThreshold.sizes.indices), title: { askLabel($0) }, style: .tabs, label: "Ask before spending")
        }
    }

    private var alertsCard: some View {
        card {
            head(.bell, "Reminders and alerts", "Alerts need notifications allowed for Ledger in iOS Settings.")
            MBRow(title: "Reminders") { MBSwitch(isOn: $reminders, label: "Reminders") }
            ForEach(PushCategory.allCases) { (c: PushCategory) in
                MBRow(title: c.title, subtitle: c.detail) { MBSwitch(isOn: pushBinding(c), label: c.title) }
            }
        }
    }

    private func pushBinding(_ c: PushCategory) -> Binding<Bool> {
        Binding<Bool>(get: { pushOn.contains(c) }, set: { (v: Bool) in
            if v { pushOn.insert(c) } else { pushOn.remove(c) }
            PushAlerts.setEnabled(c, v)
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

    private var savesCard: some View {
        Button { store.push(.saves) } label: {
            HStack(spacing: MB.Space.m) {
                head(.document, "Saved careers", currentCareer)
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-saves")
    }

    private var playerName: String {
        local.shown(store.engine?.state.player.name ?? "")
    }

    private var currentCareer: String {
        let week: Int = (store.engine?.state.week ?? 0) + 1
        return "\(playerName) \u{00B7} Week \(week)"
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

    private var redeemCard: some View {
        Button { showRedeem = true } label: {
            HStack(spacing: MB.Space.m) {
                head(.gift, "Redeem code", "A gift code adds in-game gold, boxes or items.")
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings-redeem")
    }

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
        return cur.short(ConfirmThreshold.limit(step: step, currency: cur))
    }
}
