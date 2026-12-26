import SwiftUI
import GameCore
import Countries
import Businesses

struct CampaignFace: Equatable {
    var name: String
    var tradeID: String
    var logoID: String
}

struct CampaignPoster: View {
    var headline: String
    var face: CampaignFace
    var colour: Int
    var height: CGFloat = 300

    var body: some View {
        let pair = PosterColours.pair(at: colour)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(headline).mbText(.pageTitle, color: .white).fixedSize(horizontal: false, vertical: true)
                MBArt(.file("trade." + face.tradeID), contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .frame(height: height * 0.5)
                    .accessibilityHidden(true)
            }
            .padding(MB.Space.l)
            Spacer(minLength: 0)
            HStack(spacing: MB.Space.s) {
                LogoTile(logoID: face.logoID, tradeID: face.tradeID, hue: "", mark: "", size: 28, still: true)
                Text(face.name).mbText(.caption, color: .white).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(MB.Space.m)
            .background(MB.pictureShade)
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .background(pair.1)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct CampaignWeekBars: View {
    var campaign: Agencies.Campaign

    var body: some View {
        let top: Double = max(1, campaign.weeks.map(\.newCustomers).max() ?? 1)
        HStack(alignment: .bottom, spacing: MB.Space.s) {
            ForEach(0..<max(campaign.length, campaign.weeks.count), id: \.self) { (i: Int) in
                VStack(spacing: MB.Space.xxs) {
                    let value: Double? = i < campaign.weeks.count ? campaign.weeks[i].newCustomers : nil
                    Text(value.map { "\(Int(saturating: jsRound($0)))" } ?? " ").mbText(.caption, color: MB.inkSoft).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    RoundedRectangle(cornerRadius: MB.Space.xxs)
                        .fill(value == nil ? MB.well : MB.brass)
                        .frame(height: max(3, 56 * (value ?? 0) / top))
                    Text("Week \(i + 1)").mbText(.caption, color: MB.inkFaint).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("New customers by week: " + campaign.weeks.map { "\(Int(saturating: jsRound($0.newCustomers)))" }.joined(separator: ", "))
    }
}

struct CampaignStage: View {
    var headline: String
    var face: CampaignFace
    var colour: Int
    var backdropID: String

    var body: some View {
        CampaignPoster(headline: headline, face: face, colour: colour, height: 240)
            .frame(maxWidth: 240)
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity)
            .background {
                CompanyBackdrop(backdropID: backdropID, tradeID: face.tradeID, still: true)
                    .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
    }
}

enum CampaignWords {
    static func marked(_ line: String, amount: String, tone: Color) -> AttributedString {
        var out = AttributedString(line)
        if let range = out.range(of: amount) { out[range].foregroundColor = tone }
        return out
    }
}

struct CampaignRunning: View {
    var campaign: Agencies.Campaign
    var week: Int
    var currency: Currency
    var face: CampaignFace
    var backdropID: String
    var channels: [String]
    var weekly: Double
    var daysToNumbers: Int
    var onExtend: () -> Void
    var onStop: () -> Void

    static func headline(_ campaign: Agencies.Campaign, currency: Currency) -> String {
        if campaign.weeks.isEmpty { return "Your ad is out" }
        if campaign.net >= 0 { return "Your ad earned \(currency.amount(campaign.net))" }
        return "Your ad is \(currency.amount(-campaign.net)) behind so far"
    }

    static func madeLine(channels: [String]) -> String {
        channels.isEmpty ? "Your campaign" : "In " + channels.joined(separator: " and ").lowercased()
    }

    static func firstNumbers(inDays days: Int) -> String {
        days <= 1 ? "The first numbers come tomorrow." : "The first numbers come when this week is over."
    }

    static func extendTitle(_ weekly: String) -> String { "One more week, \(weekly)" }

    static func freshness(_ interest: Double) -> String { interest < 0.75 ? "This ad is getting old." : "People still like the ad." }

    static func freshWord(_ interest: Double) -> String { interest < 0.75 ? "Worn" : "Fresh" }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            CampaignStage(headline: campaign.headline, face: face, colour: campaign.colour, backdropID: backdropID)
            if campaign.weeks.isEmpty {
                CityPageHeading(title: Self.headline(campaign, currency: currency), text: Self.firstNumbers(inDays: daysToNumbers))
                progress
            } else {
                Text(CampaignWords.marked(Self.headline(campaign, currency: currency), amount: currency.amount(abs(campaign.net)), tone: campaign.net >= 0 ? MB.gain : MB.loss))
                    .mbText(.pageTitle, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("That is after its price. " + campaign.reason(week: week)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                CampaignWeekBars(campaign: campaign)
                CampaignFigures(campaign: campaign, currency: currency, third: (Self.freshWord(campaign.interest(week: week)), Self.freshness(campaign.interest(week: week))))
            }
            HStack(spacing: MB.Space.s) {
                Button("Stop it") { MBHaptics.play(.tick); onStop() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("marketing-stop")
                Button(Self.extendTitle(currency.amount(weekly))) { MBHaptics.play(.tick); onExtend() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("marketing-extend")
            }
            MBRow(title: "\(campaign.agency) made it",
                  subtitle: campaign.weeks.isEmpty ? Self.madeLine(channels: channels)
                      : "Week \(campaign.weekNumber(week: week)) of \(campaign.length). \(Self.freshness(campaign.interest(week: week))) " + Self.madeLine(channels: channels), leading: {
                MBPortrait(face: nil, name: campaign.agency, mood: nil, size: .m, label: campaign.agency, ring: .none)
            })
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack {
                Text("Week \(campaign.weekNumber(week: week)) of \(campaign.length)").mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text("\(currency.amount(campaign.price)) in all").mbText(.caption, color: MB.inkSoft)
            }
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MBInk(MB.well))
                    Capsule().fill(MB.brass).frame(width: g.size.width * Double(campaign.weekNumber(week: week)) / Double(campaign.length))
                }
            }
            .frame(height: MB.Space.s)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CampaignResult: View {
    var campaign: Agencies.Campaign
    var week: Int
    var currency: Currency
    var face: CampaignFace
    var backdropID: String
    var onRate: (Int) -> Void
    var onNew: () -> Void

    static func headline(net: Double, amount: (Double) -> String) -> String {
        net >= 0 ? "Your ad earned \(amount(net))" : "Your ad cost \(amount(-net)) more than it brought"
    }

    var body: some View {
        let last: Int = campaign.weeks.last?.week ?? week
        VStack(alignment: .leading, spacing: MB.Space.l) {
            CampaignStage(headline: campaign.headline, face: face, colour: campaign.colour, backdropID: backdropID)
            if !campaign.weeks.isEmpty {
                Text(CampaignWords.marked(Self.headline(net: campaign.net, amount: { currency.amount($0) }), amount: currency.amount(abs(campaign.net)),
                                          tone: campaign.net >= 0 ? MB.gain : MB.loss))
                    .mbText(.pageTitle, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("That is after its price. " + campaign.reason(week: last)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                CampaignFigures(campaign: campaign, currency: currency, third: nil)
                CampaignWeekBars(campaign: campaign)
                CampaignInterest(interest: campaign.interest(week: last))
            }
            if campaign.orderID != nil || campaign.ownCompanyID != nil {
                CampaignStars(agency: campaign.agency, rating: campaign.rating, onRate: onRate)
            }
            Button("Ask agencies for a new one") { MBHaptics.play(.tick); onNew() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("marketing-new")
        }
    }
}

struct CampaignFigures: View {
    var campaign: Agencies.Campaign
    var currency: Currency
    var third: (value: String, label: String)?

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            figure("\(Int(saturating: jsRound(campaign.newCustomers)))", "new customers", tone: MB.ink)
            figure((campaign.net >= 0 ? "+" : "\u{2212}") + currency.amount(abs(campaign.net)), "after the cost", tone: campaign.net >= 0 ? MB.gain : MB.loss)
            if let third { figure(third.value, third.label, tone: MB.ink) }
        }
    }

    private func figure(_ value: String, _ label: String, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure, color: tone).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CampaignInterest: View {
    var interest: Double

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MBInk(MB.well))
                    Capsule().fill(MB.brass).frame(width: g.size.width * min(1, max(0, interest)))
                }
            }
            .frame(height: MB.Space.s)
            HStack {
                Text("Interest in this ad").mbText(.body)
                Spacer(minLength: MB.Space.s)
                Text(Figures.percent(interest, decimals: 0)).mbText(.rowFigure)
            }
        }
        .accessibilityElement(children: .combine)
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
