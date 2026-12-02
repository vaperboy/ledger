import SwiftUI
import GameCore
import Simulation

struct SettingsView: View {
    var embedded = false
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(OnlineSession.self) private var online
    @State private var haptics = MBHaptics.enabled
    @State private var sounds = MBSound.isEnabled
    @State private var reminders: Bool = Reminders.enabled
    @State private var pushOn: Set<PushCategory> = Set(PushAlerts.enabledCategories)
    @State private var pending: PendingAction?
    @State private var showAdmin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                AccountSettingsGroup()
                lookGroup
                feelGroup
                alertsGroup
                if store.engine != nil { helpGroup }
                if store.engine != nil && !embedded { savingGroup }
                proGroup
                gameGroup
                DeleteAccountGroup()
            }
            .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s).padding(.bottom, MB.Space.l)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .onChange(of: haptics) { _, v in MBHaptics.enabled = v; if v { MBHaptics.play(.pressMain) }; store.saved("haptic feedback " + (v ? "on" : "off")) }
        .onChange(of: sounds) { _, v in MBSound.isEnabled = v; store.saved("sounds " + (v ? "on" : "off")) }
        .onChange(of: reminders) { _, v in Reminders.enabled = v; store.saved("reminders " + (v ? "on" : "off")) }
        .mbConfirm($pending)
        .navigationDestination(isPresented: $showAdmin) { AdminAccessView() }
    }

    private var lookGroup: some View {
        group("Profile") {
            if store.engine != nil {
                Button { store.openProfile() } label: { plainRow(MBGlyph.person, "Profile", detail: "Your name, look, friend code and who can see you", chevron: true) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("settings-profile")
            }
        }
    }

    private var feelGroup: some View {
        group("Feel") {
            toggleRow(MBGlyph.phone, "Haptic feedback", isOn: $haptics)
            rule
            toggleRow(MBGlyph.phone, "Sounds", detail: "Short cues, silent when the ringer is muted", isOn: $sounds)
        }
    }

    private var alertsGroup: some View {
        group("Alerts", footer: "Push alerts arrive only on builds signed for notifications.") {
            toggleRow(MBGlyph.clock, "Reminders", isOn: $reminders)
            ForEach(PushCategory.allCases) { (c: PushCategory) in
                rule
                toggleRow(c.glyph, c.title, detail: c.detail, isOn: pushBinding(c))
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

    private var helpGroup: some View {
        group("Help") {
            Button { askReplay() } label: {
                plainRow(MBGlyph.info, "Replay the tutorial", detail: "\(Tutorial.stepCount) short steps on your own company", chevron: true)
            }.buttonStyle(MBPressStyle())
            .accessibilityIdentifier("settings-replay-tutorial")
        }
    }

    private func askReplay() {
        pending = PendingAction(title: "Replay the tutorial?", message: "The \(Tutorial.stepCount) steps start again from the first one. Nothing in your game changes.",
                                button: "Replay") {
            store.tutorialReplay()
            store.show("The tutorial starts again.", tone: "good")
        }
    }

    private var savingGroup: some View {
        group("Saves", footer: "The game saves itself after every day.") {
            NavigationLink {
                MBScroll { SaveSlotsView() }.mbScreen(title: "Save slots", subtitle: "Your careers")
            } label: {
                plainRow(MBGlyph.save, "Save slots", detail: "Each slot is its own career", chevron: true)
            }.buttonStyle(MBPressStyle())
        }
    }

    private var proGroup: some View {
        group("Ledger Pro") {
            plainRow(MBGlyph.lock, "Plan", value: planName)
            if let end = ent.plusRenews {
                rule
                plainRow(MBGlyph.info, "Plus renews", value: end.formatted(date: .abbreviated, time: .omitted))
            }
            if ent.isPlus {
                rule
                Button { Task { await ent.manageSubscription() } } label: { plainRow(MBGlyph.settings, "Manage subscription", chevron: true) }
                    .buttonStyle(MBPressStyle())
            }
            #if DEBUG
            rule
            Button { cycleDebugPlan() } label: { plainRow(MBGlyph.info, "Debug plan", value: ent.debugMode.rawValue) }
                .buttonStyle(MBPressStyle())
            #endif
        }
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

    private var gameGroup: some View {
        group("Game") {
            if store.engine != nil || online.isSignedIn {
                Button { askLeave() } label: {
                    plainRow(MBGlyph.exit, leaveTitle, detail: store.engine != nil ? "Saved first" : "", tint: MB.loss, chevron: true)
                }.buttonStyle(MBPressStyle())
                .accessibilityIdentifier("settings-sign-out")
                rule
            }
            plainRow(MBGlyph.info, "Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                .onTapGesture(count: 5) { if TestHooks.galleryAllowed && !embedded { MBHaptics.play(.tick); store.push(.gallery) } }
                #if DEBUG
                .onLongPressGesture(minimumDuration: 1.5) { if !embedded { MBHaptics.play(.tick); showAdmin = true } }
                #endif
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

    private var rule: some View { MBHairline().padding(.leading, MB.Icon.m + MB.Space.m) }

    private func group<Content: View>(_ title: String, footer: String = "", @ViewBuilder _ content: () -> Content) -> some View {
        let inner = content()
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint).padding(.horizontal, MB.Space.m)
            VStack(alignment: .leading, spacing: 0) { inner }
                .padding(.horizontal, MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            if !footer.isEmpty {
                Text(footer).mbText(.caption).padding(.horizontal, MB.Space.m).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func titleBlock(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.name).fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty { Text(detail).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func toggleRow(_ glyph: String, _ title: String, detail: String = "", isOn: Binding<Bool>) -> some View {
        HStack(spacing: MB.Space.m) {
            MBGlyphView(glyph: glyph, tint: MB.brass)
            titleBlock(title, detail)
            Spacer(minLength: MB.Space.s)
            MBSwitch(isOn: isOn, label: title)
        }
        .padding(.vertical, MB.Space.s).frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    private func plainRow(_ glyph: String, _ title: String, detail: String = "", value: String = "", tint: Color = MB.brass, chevron: Bool = false) -> some View {
        HStack(spacing: MB.Space.m) {
            MBGlyphView(glyph: glyph, tint: tint)
            titleBlock(title, detail)
            Spacer(minLength: MB.Space.s)
            if !value.isEmpty { Text(value).mbText(.rowFigure, color: MB.inkSoft) }
            if chevron { MBGlyphView(glyph: MBGlyph.chevron, size: MB.Icon.s, tint: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.s).frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
