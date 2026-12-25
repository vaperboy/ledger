import SwiftUI

extension MBTalkRouter {
    static func dealTalk(deal: String, otherName: String, thread: [MBChatMessage]) -> MBTalk {
        let party: MBTalkParty = dealParty(otherName)
        return MBTalk(id: "deal.\(deal)", kind: .deal, party: party, title: otherName, status: .waiting, messages: spoken(thread, by: party))
    }

    static func dealParty(_ name: String) -> MBTalkParty {
        MBTalkParty(name: name, role: "Player", player: MBTalkPlayer(colour: AvatarCatalog.colour(for: name), seed: name))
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
                TalkScreen(talk: MBTalkRouter.dealTalk(deal: deal, otherName: otherName, thread: thread.shown),
                             live: MBTalkRouter.dealTalk(deal: deal, otherName: otherName, thread: thread.shown))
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
