import SwiftUI

extension MBTalkRouter {
    static func dealTalk(deal: String, otherName: String, thread: [MBChatMessage]) -> MBTalk {
        MBTalk(id: "deal.\(deal)", kind: .deal, party: MBTalkParty(name: otherName, role: "Player", icon: .signature), title: otherName,
               status: .waiting, messages: thread)
    }
}

struct DealChatHost: View {
    @Environment(OnlineSession.self) private var online
    var deal: String
    var otherName: String
    @State private var thread: ServerChatThread?

    var body: some View {
        Group {
            if let thread {
                TalkScreen(talk: MBTalkRouter.dealTalk(deal: deal, otherName: otherName, thread: thread.messages),
                             live: MBTalkRouter.dealTalk(deal: deal, otherName: otherName, thread: thread.messages))
                    .onAppear { thread.open() }
                    .onDisappear { thread.close() }
            } else {
                Color.clear.mbScreen(title: otherName, subtitle: "Player")
            }
        }
        .task {
            guard thread == nil, let me = online.accountID else { return }
            thread = ServerChatThread(thread: .deal(deal), me: me, other: "", otherName: otherName)
        }
        .accessibilityIdentifier("deal-chat")
    }
}
