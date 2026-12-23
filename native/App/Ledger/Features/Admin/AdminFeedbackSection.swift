import SwiftUI

struct AdminFeedbackSection: View {
    let model: AdminFeedbackModel
    @Binding var pending: PendingAction?
    @Environment(OnlineSession.self) private var online

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            AdminHeading(title: "Feedback", note: "What players sent from the app, newest first.")
            filters
            if let failure = model.failure { AdminBanner(text: failure, tint: MB.loss) }
            if model.items.isEmpty {
                if model.loading || !model.loaded {
                    MBSkeletonCard(kind: .strip)
                } else {
                    Text(model.filter == nil ? "No feedback yet." : "No " + (model.filter?.title.lowercased() ?? "") + " feedback yet.")
                        .mbText(.caption, color: MB.inkFaint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, MB.Space.xl)
                        .accessibilityIdentifier("admin-feedback-empty")
                }
            } else {
                AdminCard {
                    VStack(spacing: 0) {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { (i: Int, item: FeedbackSummary) in
                            if i > 0 { MBHairline() }
                            NavigationLink {
                                FeedbackDetailScreen(model: model, summary: item, service: online.service)
                                    .mbPhoneStyle(PhoneApp.admin.mbAccent)
                            } label: {
                                AdminFeedbackRow(item: item)
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("admin-feedback-row-" + item.id)
                        }
                    }
                }
                if !model.noOlder {
                    Button("Show older") { MBHaptics.play(.tick); Task { await model.loadOlder() } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("admin-feedback-older")
                }
            }
        }
        .task { if !model.loaded { await model.load() } }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                MBChip(title: "All", isSelected: model.filter == nil) { Task { await model.select(nil) } }
                    .accessibilityIdentifier("admin-feedback-filter-all")
                ForEach(FeedbackKind.allCases) { (k: FeedbackKind) in
                    MBChip(title: k.title, isSelected: model.filter == k) { Task { await model.select(k) } }
                        .accessibilityIdentifier("admin-feedback-filter-" + k.rawValue)
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

struct AdminFeedbackRow: View {
    let item: FeedbackSummary

    var body: some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(item.preview).mbText(.body, color: MB.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(item.kind.title + " \u{00B7} " + item.player.name + " \u{00B7} " + item.at.formatted(.dateTime.day().month(.abbreviated).hour().minute())
                     + (item.hasScreenshot ? " \u{00B7} screenshot" : ""))
                    .mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            Spacer(minLength: MB.Space.s)
            if item.rewarded { Text("Rewarded").mbText(.caption, color: MB.gain) }
            MBIconView(.chevron, size: 14, color: MB.inkFaint)
        }
        .padding(.vertical, MB.Space.xs)
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
    }
}

struct FeedbackDetailScreen: View {
    let model: AdminFeedbackModel
    let summary: FeedbackSummary
    let service: any FeedbackService
    @State private var detail: FeedbackDetail?
    @State private var picture: UIImage?
    @State private var pictureFailed = false
    @State private var failure: String?
    @State private var pending: PendingAction?
    @State private var reward: TesterRewardModel?

    var body: some View {
        MBScroll {
            if let d = detail {
                content(d)
            } else if let failure {
                MBEmptyState.error(title: failure, retry: { Task { await load() } })
            } else {
                MBSkeletonCard(kind: .hero)
            }
        }
        .mbScreen(title: summary.kind.title, subtitle: summary.player.name, accent: PhoneApp.admin.mbAccent)
        .mbConfirm($pending)
        .task { await load() }
        .accessibilityIdentifier("feedback-detail")
    }

    @ViewBuilder private func content(_ d: FeedbackDetail) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(d.kind.title + " \u{00B7} " + d.at.formatted(.dateTime.day().month(.abbreviated).year().hour().minute())).mbText(.overline, color: MB.inkFaint)
                Text(d.body).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("feedback-detail-text")
            }
        }
        if d.screenshot != nil { screenshotCard }
        AdminCard {
            VStack(spacing: 0) {
                AdminRow(title: "Player", detail: d.player.code, value: d.player.name)
                AdminRow(title: "Device", value: d.device.isEmpty ? "Unknown" : d.device)
                AdminRow(title: "iOS", value: d.os.isEmpty ? "Unknown" : d.os)
                AdminRow(title: "Build", value: d.build.isEmpty ? "Unknown" : d.build)
            }
        }
        if let reward { TesterRewardRow(model: reward, pending: $pending) }
        Color.clear.frame(height: MB.Space.touch * 2).accessibilityHidden(true)
    }

    @ViewBuilder private var screenshotCard: some View {
        AdminCard {
            if let picture {
                Image(uiImage: picture)
                    .resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
                    .accessibilityLabel("Screenshot from the player")
                    .accessibilityIdentifier("feedback-detail-shot")
            } else if pictureFailed {
                Text("The screenshot could not be loaded.").mbText(.caption, color: MB.inkSoft)
            } else {
                MBSkeletonCard(kind: .strip)
            }
        }
    }

    private func load() async {
        failure = nil
        do {
            let d: FeedbackDetail = try await model.detail(summary.id)
            detail = d
            reward = TesterRewardModel(service: service, playerID: d.player.id, playerName: d.player.name, feedbackID: d.id, known: d.rewarded,
                                       onRewarded: { (id: String) -> Void in model.markRewarded(player: id) })
            if let path = d.screenshot {
                if let data = await model.screenshot(path), let image = UIImage(data: data) { picture = image } else { pictureFailed = true }
            }
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }
}

struct TesterRewardRow: View {
    let model: TesterRewardModel
    @Binding var pending: PendingAction?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let done = model.done { AdminBanner(text: done, tint: MB.gain).accessibilityIdentifier("tester-reward-done") }
            if let failure = model.failure { AdminBanner(text: failure, tint: MB.loss).accessibilityIdentifier("tester-reward-failure") }
            if model.rewarded == true {
                AdminCard {
                    AdminRow(title: "Game tester rewarded", detail: "The Tester badge, 500 gold and a thank-you message were sent once.")
                }
                .accessibilityIdentifier("tester-reward-given")
            } else {
                Button("Reward game tester") {
                    MBHaptics.play(.tick)
                    pending = PendingAction.online(title: "Reward " + model.playerName + " as a game tester?",
                                                   effect: model.playerName + " gets the Tester badge, 500 gold and a thank-you message in their Inbox. A player can be rewarded once. It is logged.",
                                                   button: "Reward", tone: .info, icon: "gift") { Task { await model.reward() } }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .environment(\.mbButtonLoading, model.busy)
                .disabled(model.busy || model.rewarded == nil)
                .accessibilityIdentifier("tester-reward-button")
            }
        }
        .task { await model.check() }
    }
}
