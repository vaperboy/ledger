import SwiftUI

struct ReminderPromptSheet: View {
    let close: () -> Void

    struct Example: Identifiable {
        var icon: MBIcon
        var title: String
        var text: String
        var id: String { title }
    }

    static let examples: [Example] = [
        Example(icon: .question, title: "A business needs an answer", text: "A question is waiting for you."),
        Example(icon: .coinIn, title: "Something of yours sold", text: "Your listing found a buyer."),
        Example(icon: .flag, title: "A rival passed you", text: "Someone is now one place above you.")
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
                        ForEach(Self.examples) { (e: Example) in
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
