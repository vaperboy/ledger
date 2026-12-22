import SwiftUI
import UIKit

struct WhatsNewHost: View {
    @ObservedObject var popups: MBPopupHost

    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(Entitlements.self) private var ent
    @Environment(\.displayScale) private var scale
    @Environment(\.mbMotion) private var motion

    private var center: WhatsNewCenter { WhatsNewCenter.shared }

    private var blocked: Bool {
        LaunchGuard.shared.blocker != nil || online.noConnection || (online.mustSignInWithApple && online.termsSettled)
    }

    private var homeReady: Bool {
        LaunchState.shared.phase == .done && !store.isLoadingSave && store.engine != nil && !store.showsGameOverPage
            && store.tab == .company && store.depth(.company) == 0
    }

    private var quiet: Bool {
        !store.popupOpen && !popups.hasVisible && store.awayReport == nil && store.recap == nil && store.workerPopup == nil
            && store.rewardReveal == nil && !store.reminderPromptOpen && !store.isAdvancing && !store.isDayTurning
            && !store.events.alarmPending && online.accountChoice == nil && ent.paywall == nil && !FoundingCenter.shared.isActive
    }

    private var ready: Bool { center.waiting && !center.presented && !blocked && homeReady && quiet }

    var body: some View {
        ZStack {
            if center.isShown {
                WhatsNewStage(pages: center.pages, paintings: center.paintings, close: close).transition(.opacity)
            }
        }
        .animation(MBMotion.resolved(.reveal, motion), value: center.isShown)
        .task(id: ready) { await open() }
        .onChange(of: blocked, initial: true) { _, value in center.suspended = value }
    }

    private func open() async {
        guard ready else { return }
        await center.loadPaintings(scale: scale)
        await MBMotion.sleep(0.4)
        guard !Task.isCancelled, ready else { return }
        store.events.beginTask(WhatsNewCenter.task)
        center.present()
        MBHaptics.play(.momentRise)
        MBSound.play(.momentRise)
    }

    private func close() {
        center.dismiss()
        store.events.endTask(WhatsNewCenter.task)
        store.prepareWelcomeBack()
    }
}

private struct WhatsNewStage: View {
    var pages: [WhatsNewPage]
    var paintings: [String: UIImage]
    var close: () -> Void

    @Environment(\.ledgerReduceMotion) private var reduceMotion

    private static let readingWidth: CGFloat = 560

    private var center: WhatsNewCenter { WhatsNewCenter.shared }
    private var last: Bool { center.index >= pages.count - 1 }

    private var selection: Binding<WhatsNewPage> {
        Binding(get: { pages[min(center.index, pages.count - 1)] },
                set: { page in if let i = pages.firstIndex(of: page) { center.index = i } })
    }

    var body: some View {
        if !pages.isEmpty {
            ZStack {
                MB.ground.ignoresSafeArea()
                VStack(spacing: MB.Space.l) {
                    pager.ignoresSafeArea(edges: .top)
                    footer
                }
                top
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("whats-new")
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { close() }
        }
    }

    @ViewBuilder private var pager: some View {
        if reduceMotion {
            let page = selection.wrappedValue
            WhatsNewPageView(page: page, image: paintings[page.feature.painting], width: Self.readingWidth)
                .id(page.id)
                .transition(.opacity)
                .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    step(value.translation.width < 0 ? 1 : -1)
                })
        } else {
            MBPager(items: pages, selection: selection) { (page: WhatsNewPage) in
                WhatsNewPageView(page: page, image: paintings[page.feature.painting], width: Self.readingWidth)
            }
        }
    }

    private var top: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                Text("What's new")
                    .mbText(.button, color: MB.ink)
                    .padding(.horizontal, MB.Space.l)
                    .padding(.vertical, MB.Space.s)
                    .background(Capsule().fill(MB.statusPillFill))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                Button(action: close) {
                    Text("Skip")
                        .mbText(.button, color: MB.ink)
                        .padding(.horizontal, MB.Space.page)
                        .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                        .background(Capsule().fill(MB.statusPillFill))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("whats-new-skip")
            }
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.top, MB.Space.s)
            Spacer()
        }
    }

    private var footer: some View {
        VStack(spacing: MB.Space.l) {
            if pages.count > 1 { dots }
            Button(last ? "Start playing" : "Next") {
                if last { close() } else { step(1) }
            }
            .buttonStyle(MBGoldButtonStyle())
            .accessibilityIdentifier("whats-new-next")
        }
        .frame(maxWidth: Self.readingWidth)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.bottom, MB.Space.l)
        .frame(maxWidth: .infinity)
    }

    private var dots: some View {
        HStack(spacing: MB.Space.s) {
            ForEach(Array(pages.indices), id: \.self) { (i: Int) in
                Capsule()
                    .fill(i == center.index ? MB.brass : MB.hairStrong)
                    .frame(width: i == center.index ? 24 : 7, height: 7)
            }
        }
        .animation(MBMotion.resolved(.pill), value: center.index)
        .accessibilityElement()
        .accessibilityLabel("Page \(center.index + 1) of \(pages.count)")
        .accessibilityIdentifier("whats-new-dots")
    }

    private func step(_ by: Int) {
        let next = min(max(center.index + by, 0), pages.count - 1)
        guard next != center.index else { return }
        if reduceMotion {
            withAnimation(MBMotion.fade) { center.index = next }
        } else {
            center.index = next
        }
    }
}

private struct WhatsNewPageView: View {
    var page: WhatsNewPage
    var image: UIImage?
    var width: CGFloat

    private static let paintingShare: CGFloat = 0.82
    private static let chromeHeight: CGFloat = 112

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            ZStack(alignment: .top) {
                painting(CGSize(width: geo.size.width, height: geo.size.height * Self.paintingShare))
                ScrollView {
                    words
                        .frame(maxWidth: width, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: max(0, geo.size.height - Self.chromeHeight), alignment: .bottom)
                        .padding(.top, Self.chromeHeight)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(page.label).mbText(.bodyStrong, color: MB.brass)
            Text(page.feature.title).mbText(.storyTitle, color: MB.inkBright)
            Text(page.feature.text).mbText(.body, color: MB.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.stageFoot)
        .background(
            LinearGradient(stops: [.init(color: MB.ground.opacity(0), location: 0), .init(color: MB.ground.opacity(0.9), location: 0.25), .init(color: MB.ground, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("whats-new-page")
    }

    private func painting(_ frame: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            if let image, image.size.width > 0, image.size.height > 0 {
                let ratio = max(frame.width / image.size.width, frame.height / image.size.height)
                let drawn = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
                let focus = CGFloat(page.feature.focus ?? 0.5)
                let left = min(max(drawn.width * focus - frame.width / 2, 0), max(drawn.width - frame.width, 0))
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: drawn.width, height: drawn.height)
                    .offset(x: -left)
            }
        }
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .clipped()
        .overlay {
            LinearGradient(stops: [.init(color: MB.ground.opacity(0), location: 0.45), .init(color: MB.ground, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
