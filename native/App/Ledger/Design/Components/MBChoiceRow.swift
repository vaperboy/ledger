import SwiftUI

struct MBChoiceRow: View {
    var title: String
    var subtitle: String = ""
    var trailing: String = ""
    var selected: Bool
    var thumb: MBThumbSpec? = nil
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                ZStack {
                    Circle().strokeBorder(selected ? MB.brass : MB.hairStrong, lineWidth: 1.5).frame(width: 20, height: 20)
                    if selected { Circle().fill(MB.brass).frame(width: 10, height: 10) }
                }
                if let thumb { MBThumbnail(thumb, size: 36) }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title.tidyText).mbText(.name).multilineTextAlignment(.leading)
                    if !subtitle.isEmpty { Text(subtitle.tidyText).mbText(.caption).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: MB.Space.s)
                if !trailing.isEmpty { Text(trailing.tidyText).mbText(.rowFigure) }
            }
            .padding(.horizontal, 14).padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(selected ? MB.selectedTop : MB.well))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
