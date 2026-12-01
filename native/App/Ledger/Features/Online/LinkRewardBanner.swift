import SwiftUI

struct LinkRewardBanner: View {
    @Environment(OnlineSession.self) private var online
    @Environment(MBEventCenter.self) private var events

    var body: some View {
        Color.clear.frame(height: 0)
            .onChange(of: online.linkReward) { _, r in
                guard let r else { return }
                events.post(MBEvent(id: "linkreward", level: .toast, family: .reward, title: "",
                                    text: "\(r.gold) gold added. Your one-time reward for linking an account.",
                                    feel: .rewardRise, sound: .reward))
                online.dismissLinkReward()
            }
    }
}
