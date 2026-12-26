import SwiftUI
import GameCore

enum HelpTopic: String, CaseIterable, Identifiable {
    case places, players, towns, rules, money

    var id: String { rawValue }

    static let city: [HelpTopic] = [.places, .players, .towns, .rules]

    var title: String {
        switch self {
        case .places: return "Places and plots"
        case .players: return "Other players"
        case .towns: return "New towns"
        case .rules: return "Rules and taxes"
        case .money: return "Money and days"
        }
    }

    var icon: MBIcon {
        switch self {
        case .places: return .worldMap
        case .players: return .team
        case .towns: return .chartUp
        case .rules: return .document
        case .money: return .coin
        }
    }

    var detail: String {
        switch self {
        case .places: return "Buy, rent or build on the Map"
        case .players: return "Their shops and signs are real"
        case .towns: return "Open when a town fills up"
        case .rules: return "Each town has its own zones"
        case .money: return "Profit, tax and loans"
        }
    }

    var lines: [String] {
        switch self {
        case .places:
            return ["Open the Map to see your town. Tap a plot or a building to see who owns it and what it costs.",
                    "You can rent a place, buy it, or buy a free plot and build on it.",
                    "A place you own can hold your own company, or you can let it out or sell it."]
        case .players:
            return ["Players share the towns with you. The name on a sign is the name of their company.",
                    "You can rent from them, trade with them, bid against them in auctions and add them as friends.",
                    "You need an account to do this. Your own game works without one."]
        case .towns:
            return ["A town has a border and grows until it reaches it.",
                    "When 85% of its places are taken, the next town in the country opens.",
                    "You are told \(RealTimeWords.days(1)) before."]
        case .rules:
            return ["Every town is split into zones. The zone decides what may be built on a plot, and the plot page says so before you pay.",
                    "Tax follows your home country. Your profit is taxed once.",
                    "Some countries also tax wealth. The Bank shows what you owe and when."]
        case .money:
            return ["Tap Next day to play one day. Seven days make a week.",
                    "What you sell, minus what it costs, is your profit.",
                    "The Bank can lend you money. You pay it back in parts, with interest."]
        }
    }
}

struct HelpScreen: View {
    let showsTutorial: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HelpBar(title: "Help")
                CityPageHeading(title: "How the city works")
                rows(HelpTopic.city)
                Text("Some companies in the city are run by the game.").mbFace(15, 600)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(MB.Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBAppLook.city.surface))
                    .accessibilityIdentifier("help-run-by-the-game")
                Text("More help").mbFace(15, 650).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    NavigationLink { SettingsPageScreen(page: .account) } label: { CityPageRow(icon: .home, title: "Your account", detail: "Sign in, backups, delete", chevron: true) }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("help-account")
                    MBHairline()
                    link(.money)
                }
                SettingsHelp(showsTutorial: showsTutorial)
            }
            .padding(.horizontal, MB.Space.page)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
        .mbAppPage()
        .mbPhoneStyle(.city)
    }

    private func rows(_ topics: [HelpTopic]) -> some View {
        VStack(spacing: 0) {
            ForEach(topics) { (t: HelpTopic) in
                if t != topics.first { MBHairline() }
                link(t)
            }
        }
    }

    private func link(_ t: HelpTopic) -> some View {
        NavigationLink { HelpTopicScreen(topic: t) } label: { CityPageRow(icon: t.icon, title: t.title, detail: t.detail, chevron: true) }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("help-" + t.rawValue)
    }
}

struct HelpTopicScreen: View {
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HelpBar(title: "Help")
                CityPageHeading(title: topic.title)
                ForEach(topic.lines, id: \.self) { (line: String) in
                    Text(line).mbFace(15.5, 500)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(MB.Space.l)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBAppLook.city.surface))
                }
            }
            .padding(.horizontal, MB.Space.page)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
        .mbAppPage()
        .mbPhoneStyle(.city)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("help-topic-" + topic.rawValue)
    }
}

private struct HelpBar: View {
    let title: String

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBAppBack()
            Text(title).mbFace(17, 650, MB.ink, .title)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            MBAppTools(place: "Settings")
        }
        .mbHeaderRow(inset: 0)
    }
}
