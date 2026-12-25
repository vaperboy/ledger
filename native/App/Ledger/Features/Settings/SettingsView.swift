import SwiftUI
import GameCore
import Simulation

struct SettingsView: View {
    var embedded = false
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var local = ProfileLocal.shared
    @State private var page: SettingsPage?
    @State private var askStep = ConfirmThreshold.step
    @State private var showAdmin = false
    @State private var showWhatsNew = false

    var body: some View {
        Group {
            if embedded { sheetPages } else { screen }
        }
        .navigationDestination(isPresented: $showAdmin) { AdminAccessView() }
        .mbSheet(isPresented: $showWhatsNew, title: "What's new", detent: .page) { WhatsNewHistory() }
        .onAppear { askStep = ConfirmThreshold.step }
    }

    private var screen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    HStack(spacing: MB.Space.s) {
                        MBAppBack(color: MB.brass)
                        Spacer(minLength: 0)
                        MBAppTools(place: "Settings")
                    }
                    .mbHeaderRow(inset: 0)
                    SettingsTitle(title: "Settings")
                }
                root
            }
            .padding(.horizontal, MB.Space.page)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
        .mbAppPage()
        .navigationDestination(item: $page) { (p: SettingsPage) in SettingsPageScreen(page: p) }
    }

    private var sheetPages: some View {
        MBScroll {
            if let page {
                HStack(spacing: MB.Space.s) {
                    MBAppBack(color: MB.brass)
                        .environment(\.mbBack, { show(nil) })
                    Text(page.title).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                SettingsPageContent(page: page, embedded: true)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .trailing).combined(with: .opacity))
            } else {
                VStack(alignment: .leading, spacing: MB.Space.xl) { root }
                    .transition(.opacity)
            }
        }
    }

    private func show(_ next: SettingsPage?) {
        withAnimation(MBMotion.tabContent) { page = next }
    }

    @ViewBuilder private var root: some View {
        let hasGame: Bool = store.engine != nil
        accountCard.mbStagger(0)
        SettingsGroup {
            SettingsLinkRow(icon: .bell, tint: MBSettingsTint.notifications, title: "Notifications", value: "\(PushPlanner.dailyCap) a day",
                            identifier: "settings-notifications", action: { show(.notifications) })
            WardrobeSettingsPart(rows: true)
        }
        .mbStagger(1)
        SettingsGroup {
            SettingsLinkRow(icon: .eye, tint: MBSettingsTint.motion, title: "Colours and motion", identifier: "settings-colours", action: { show(.colours) })
            SettingsLinkRow(icon: .document, tint: MBSettingsTint.spending, title: "Text size", value: TextSizeWords.name(type),
                            identifier: "settings-text-size", action: { show(.textSize) })
            if hasGame {
                SettingsLinkRow(icon: .coin, tint: MBSettingsTint.spending, title: "Ask before spending",
                                value: SettingsSpending.label(askStep, currency: store.engine?.homeCurrency),
                                identifier: "settings-spending", action: { show(.spending) })
            }
        }
        .mbStagger(2)
        SettingsGroup {
            SettingsLinkRow(icon: .lock, tint: MBSettingsTint.privacy, title: "Privacy and data", identifier: "settings-privacy-data", action: { show(.privacy) })
            SettingsLinkRow(icon: .star, tint: MBSettingsTint.news, title: "What's new", identifier: "settings-whats-new", action: { showWhatsNew = true })
            SettingsLinkRow(icon: .question, tint: MBSettingsTint.help, title: "Help and support", identifier: "settings-help", action: { show(.help) })
        }
        .mbStagger(3)
        SettingsPlanCard().mbStagger(4)
        version
    }

    private var accountCard: some View {
        Button {
            MBHaptics.play(.tick)
            show(.account)
        } label: {
            HStack(spacing: MB.Space.l) {
                AvatarHead(look: local.avatar, size: SettingsRowMetrics.avatar)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(accountName).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    Text("Account, saves and sign-in").mbText(.caption).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft).accessibilityHidden(true)
            }
            .padding(MB.Space.l)
            .background(RoundedRectangle(cornerRadius: palette.look.radii.card, style: .continuous).fill(palette.surface))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("settings-account")
    }

    private var accountName: String {
        let name: String = local.shown(store.engine?.state.player.name ?? online.profile?.displayName ?? "")
        return name.isEmpty ? "Account" : name
    }

    private var version: some View {
        Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
            .mbText(.micro, color: MB.inkSoft)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
            .onTapGesture(count: 5) { if TestHooks.galleryAllowed && !embedded { MBHaptics.play(.tick); store.push(.gallery) } }
            .onLongPressGesture(minimumDuration: 1.5) { if !embedded { MBHaptics.play(.tick); showAdmin = true } }
    }
}
