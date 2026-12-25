import SwiftUI

struct ReminderPromptSheet: View {
    let close: () -> Void

    static let examples: [(icon: MBIcon, title: String, text: String)] = [
        (.question, "A business needs an answer", "A question is waiting for you."),
        (.coinIn, "Something of yours sold", "Your listing found a buyer."),
        (.flag, "A rival passed you", "Someone is now one place above you.")
    ]

    var body: some View {
        ZStack {
            Rectangle().fill(MBInk(MB.groundDeep)).ignoresSafeArea()
            VStack(spacing: MB.Space.m) {
                ScrollView {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        Text("Should we tell you when something happens?").mbText(.momentTitle, color: MB.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Self.examples, id: \.title) { (e: (icon: MBIcon, title: String, text: String)) in
                            HStack(spacing: MB.Space.m) {
                                MBIconView(e.icon, size: MB.Icon.l, color: MB.brass)
                                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(e.title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                                    Text(e.text).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .mbCard()
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("At most 3 a day, none at night. Choose in Settings.").mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Reminders.requestPermission()
                    close()
                } label: {
                    Text("Allow reminders").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("reminders-allow")
                Button("Not now", action: close)
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(minHeight: MB.Space.touch)
                    .accessibilityIdentifier("reminders-later")
            }
            .frame(maxWidth: 480)
            .padding(MB.Space.page)
        }
    }
}
