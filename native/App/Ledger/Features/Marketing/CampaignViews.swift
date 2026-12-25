import SwiftUI
import GameCore
import Countries
import Businesses

struct CampaignPoster: View {
    var headline: String
    var name: String
    var colour: Int
    var art: MBArtKey
    var height: CGFloat = 150

    var body: some View {
        let pair = PosterColours.pair(at: colour)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(headline).mbText(.screenTitle, color: .white).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            MBArt(art)
                .frame(maxWidth: .infinity)
                .frame(height: height * 0.42)
                .accessibilityHidden(true)
            Spacer(minLength: MB.Space.s)
            Text(name).mbText(.caption, color: .white)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .background(LinearGradient(colors: [pair.0, pair.1], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct CampaignFigures: View {
    var campaign: Agencies.Campaign
    var currency: Currency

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
    var onExtend: () -> Void
    var onStop: () -> Void

    var body: some View {
        let top: Double = max(1, campaign.weeks.map(\.newCustomers).max() ?? 1)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Week \(max(1, week - campaign.start)) of \(campaign.end - campaign.start)").mbText(.cardTitle)
                Text("\(campaign.agency). \(channels.joined(separator: " and "))").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if campaign.weeks.isEmpty {
                Text("The first numbers come when the week is over.").mbText(.body, color: MB.inkSoft)
            } else {
                HStack(alignment: .bottom, spacing: MB.Space.xs) {
                    ForEach(campaign.weeks.indices, id: \.self) { (i: Int) in
                        Capsule().fill(MB.brass).frame(maxWidth: 24).frame(height: max(3, 56 * campaign.weeks[i].newCustomers / top))
                    }
                }
                .accessibilityHidden(true)
                CampaignFigures(campaign: campaign, currency: currency)
                CampaignInterest(value: campaign.interest(week: week))
                Text(campaign.reason(week: week)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: MB.Space.s) {
                Button("Run one more week") { MBHaptics.play(.tick); onExtend() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("marketing-extend")
                Button("Stop it") { MBHaptics.play(.tick); onStop() }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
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
            CampaignPoster(headline: campaign.headline, name: companyName, colour: campaign.colour, art: art, height: 220)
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
