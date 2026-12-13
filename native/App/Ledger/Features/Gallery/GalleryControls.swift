#if DEBUG
import SwiftUI

struct GalleryControls: View {
    @State private var range = 1
    @State private var tab = 0

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Button("Cancel", role: .cancel) {}
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .accessibilityIdentifier("gallery-control-quiet")
            Button("Not now") {}
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("gallery-control-secondary")
            Button {} label: {
                HStack(spacing: MB.Space.s) {
                    Text("Continue")
                    MBIconView(.arrowRight, size: MB.Icon.s, color: MB.brass)
                }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("gallery-control-primary")
            MBRoundButton(icon: .plus, label: "Add") {}
                .accessibilityIdentifier("gallery-control-round")
            MBHoldButton(title: "Hold to buy", doneTitle: "Bought", tone: .gold, identifier: "gallery-control-holdGold") {}
            MBHoldButton(title: "Hold to sell", doneTitle: "Sold", tone: .danger, identifier: "gallery-control-holdDanger") {}
            MBSegmented(selection: $range, items: [0, 1, 2, 3], title: { (i: Int) -> String in ["1D", "1W", "1M", "1Y"][i] }, style: .range, label: "Range")
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("gallery-control-segRange")
            MBSegmented(selection: $tab, items: [0, 1, 2], title: { (i: Int) -> String in ["Overview", "People", "Money"][i] }, style: .tabs, label: "Section")
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("gallery-control-segTabs")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
