import SwiftUI

struct WhatsNewHistory: View {
    var updates: [WhatsNewUpdate] = WhatsNewCatalog.updates

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                ForEach(updates) { (update: WhatsNewUpdate) in section(update) }
            }
            .padding(MB.Space.l)
        }
    }

    private func section(_ update: WhatsNewUpdate) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(update.name).mbText(.screenTitle, color: MB.inkBright)
                if let day = day(update.date) { Text(day).mbText(.caption, color: MB.inkSoft) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ForEach(update.shownFeatures, id: \.self) { (feature: WhatsNewFeature) in row(feature) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whats-new-update-" + update.id)
    }

    private func row(_ feature: WhatsNewFeature) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            MBArtCover(key: .painting(feature.painting))
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(feature.title).mbText(.cardTitle, color: MB.ink)
                Text(feature.text).mbText(.caption, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func day(_ text: String?) -> String? {
        guard let text else { return nil }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        return parser.date(from: text)?.formatted(date: .long, time: .omitted)
    }
}
