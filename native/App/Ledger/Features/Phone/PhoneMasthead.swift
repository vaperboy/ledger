import SwiftUI

struct PhoneMasthead<Figure: View>: View {
    let app: PhoneApp
    let kicker: String
    let title: String
    var detail: String = ""
    @ViewBuilder var figure: () -> Figure

    var body: some View {
        let accent: MBAccent = app.mbAccent
        HStack(alignment: .center, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(kicker).mbText(.overline, color: accent.color)
                Text(title).mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty { Text(detail).mbText(.caption).lineLimit(2) }
            }
            Spacer(minLength: MB.Space.s)
            figure()
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .mbCardTint(accent.color)
        .overlay(alignment: .leading) {
            Capsule().fill(accent.color).frame(width: 3).padding(.vertical, MB.Space.m)
        }
        .accessibilityElement(children: .combine)
    }
}

extension PhoneMasthead where Figure == EmptyView {
    init(app: PhoneApp, kicker: String, title: String, detail: String = "") {
        self.init(app: app, kicker: kicker, title: title, detail: detail) { EmptyView() }
    }
}
