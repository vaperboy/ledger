import SwiftUI
import GameCore
import Countries
import Businesses

struct CampaignPoster: View {
    var headline: String
    var name: String
    var colour: Int
    var art: MBArtKey
    var height: CGFloat = 300

    var body: some View {
        let pair = PosterColours.pair(at: colour)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(headline).mbText(.pageTitle, color: .white).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            MBArt(art, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(height: height * 0.5)
                .accessibilityHidden(true)
            Spacer(minLength: MB.Space.s)
            Text(name).mbText(.caption, color: .white)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .background(pair.1)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct CampaignFigures: View {
    var campaign: Agencies.Campaign
    var currency: Currency
    var interest: Double? = nil

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("+\(Int(saturating: jsRound(campaign.newCustomers)))").mbText(.cardFigure).monospacedDigit()
                Text("new customers").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                MBRollingFigure(value: campaign.net, currency: currency, role: .cardFigure, kind: .change, feedback: false)
                Text("after the cost").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let interest {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(interest < 0.75 ? "Getting old" : "Fresh").mbText(.cardFigure, color: interest < 0.75 ? MB.caution : MB.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(Figures.percent(interest, decimals: 0)) interest").mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct CampaignInterest: View {
    var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Interest in this ad \(Figures.percent(value, decimals: 0))").mbText(.caption, color: value < 0.75 ? MB.caution : MB.inkSoft)
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MB.well)
                    Capsule().fill(value < 0.75 ? MB.caution : MB.gain).frame(width: g.size.width * min(1, max(0, value)))
                }
            }
            .frame(height: 6)
            if value < 0.75 { Text("Getting old").mbText(.caption, color: MB.caution) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct CampaignRunning: View {
    var campaign: Agencies.Campaign
    var week: Int
    var currency: Currency
    var channels: [String]
    var weekly: Double
    var daysToNumbers: Int
    var onExtend: () -> Void
    var onStop: () -> Void

    static func headline(_ campaign: Agencies.Campaign, week: Int) -> String {
        campaign.weeks.isEmpty ? "It is running" : campaign.reason(week: week)
    }

    static func agencyLine(_ agency: String, channels: [String]) -> String {
        channels.isEmpty ? "\(agency) is running your campaign" : "\(agency) is running: \(channels.joined(separator: " and "))"
    }

    static func firstNumbers(inDays days: Int) -> String {
        days <= 1 ? "First numbers tomorrow." : "First numbers in \(days) days."
    }

    static func extendTitle(_ weekly: String) -> String { "One more week, \(weekly)" }

    var body: some View {
        let top: Double = max(1, campaign.weeks.map(\.newCustomers).max() ?? 1)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(Self.headline(campaign, week: week)).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                Text("Week \(campaign.weekNumber(at: week)) of \(campaign.end - campaign.start). \u{201C}\(campaign.headline)\u{201D}").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if campaign.weeks.isEmpty {
                Text(Self.firstNumbers(inDays: daysToNumbers)).mbText(.body)
            } else {
                HStack(alignment: .bottom, spacing: MB.Space.xs) {
                    ForEach(campaign.weeks.indices, id: \.self) { (i: Int) in
                        Capsule().fill(MB.brass).frame(maxWidth: 24).frame(height: max(3, 56 * campaign.weeks[i].newCustomers / top))
                    }
                }
                .accessibilityHidden(true)
                CampaignFigures(campaign: campaign, currency: currency, interest: campaign.interest(week: week))
            }
            Text(Self.agencyLine(campaign.agency, channels: channels)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: MB.Space.s) {
                Button(Self.extendTitle(currency.amount(weekly))) { MBHaptics.play(.tick); onExtend() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("marketing-extend")
                Button("Stop it") { MBHaptics.play(.tick); onStop() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("marketing-stop")
            }
        }
    }
}

struct CampaignResult: View {
    var campaign: Agencies.Campaign
    var week: Int
    var currency: Currency
    var companyName: String
    var art: MBArtKey
    var onRate: (Int) -> Void
    var onNew: () -> Void

    var body: some View {
        let last: Int = campaign.weeks.last?.week ?? week
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("How it went").mbText(.cardTitle)
            CampaignPoster(headline: campaign.headline, name: companyName, colour: campaign.colour, art: art)
            if !campaign.weeks.isEmpty {
                Text(campaign.net >= 0 ? "Worth it" : "Cost more than it brought").mbText(.name, color: campaign.net >= 0 ? MB.gain : MB.loss)
                CampaignFigures(campaign: campaign, currency: currency)
                CampaignInterest(value: campaign.interest(week: last))
                Text(campaign.reason(week: last)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            CampaignStars(agency: campaign.agency, rating: campaign.rating, onRate: onRate)
            Button("Ask agencies for a new version") { MBHaptics.play(.tick); onNew() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("marketing-new")
        }
    }
}

private struct CampaignStars: View {
    var agency: String
    var rating: Int?
    var onRate: (Int) -> Void

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            Text(rating == nil ? "Rate the agency" : "Your rating").mbText(.body)
            Spacer(minLength: MB.Space.s)
            ForEach(1...5, id: \.self) { (star: Int) in
                Button {
                    MBHaptics.play(.select)
                    onRate(star)
                } label: {
                    MBIconView(.star, size: MB.Icon.m, color: star <= (rating ?? 0) ? MB.brass : MB.inkFaint)
                        .frame(width: 32, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .disabled(rating != nil)
                .accessibilityLabel("Rate \(agency) \(star) of 5")
                .accessibilityAddTraits(star == rating ? .isSelected : [])
                .accessibilityIdentifier("marketing-rate-\(star)")
            }
        }
    }
}
