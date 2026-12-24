import SwiftUI
import UIKit
import GameCore
import Countries
import Employees
import Finance
import Businesses
import Simulation

struct TeamInitials: View {
    var name: String?
    var size: CGFloat = 42
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    private var grown: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type))
        return max(size, UIFontMetrics(forTextStyle: .title3).scaledValue(for: size, compatibleWith: traits))
    }

    private var letters: String {
        guard let name else { return "" }
        let parts: [Substring] = name.split(separator: " ")
        let first: String = parts.first.map { String($0.prefix(1)) } ?? ""
        let last: String = parts.count > 1 ? (parts.last.map { String($0.prefix(1)) } ?? "") : ""
        return (first + last).uppercased()
    }

    var body: some View {
        if name == nil {
            MBIconView(.plus, size: MB.Icon.m, color: MB.inkSoft).frame(width: size, height: size).background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MBPageInk(MB.well)))
        } else {
            let mark = Text(letters).font(MBFont.custom(size: size * 0.38, weight: 600, figure: false, relativeTo: .title3, type: type)).foregroundStyle(palette.onPage(MB.brass))
            let wash: Color = palette.onPage(MB.brassWash)
            Canvas { context, canvas in
                context.fill(Path(ellipseIn: CGRect(origin: .zero, size: canvas)), with: .color(wash))
                context.draw(mark, at: CGPoint(x: canvas.width / 2, y: canvas.height / 2))
            }
            .frame(width: grown, height: grown)
            .accessibilityHidden(true)
        }
    }
}

struct PersonCard: View {
    var name: String?
    var role: String
    var scope: String
    var note: String = ""
    var noteTint: Color = MB.inkFaint
    var wage: String? = nil
    var chevron = true
    var roleKey: String? = nil
    var face: String? = nil

    init(row: ManagementRow, chevron: Bool = true) {
        self.name = row.name; self.role = row.role; self.scope = row.scope
        self.note = row.line; self.noteTint = row.lineTint; self.wage = row.wage; self.chevron = chevron
        self.face = row.face
    }

    init(name: String?, role: String, scope: String, note: String = "", noteTint: Color = MB.inkFaint, wage: String? = nil, chevron: Bool = true, roleKey: String? = nil, face: String? = nil) {
        self.name = name; self.role = role; self.scope = scope
        self.note = note; self.noteTint = noteTint; self.wage = wage; self.chevron = chevron; self.roleKey = roleKey
        self.face = face
    }

    @ViewBuilder private var portrait: some View {
        if name == nil {
            TeamInitials(name: nil)
        } else {
            MBThumbnail(kind: .person, key: roleKey ?? role, size: 42, initials: name, face: face)
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            portrait
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text((name ?? "Vacant")).mbText(.name, color: name == nil ? MB.inkSoft : MB.ink)
                Text((role + " \u{00B7} " + scope)).mbText(.caption, color: MB.inkSoft)
                if !note.isEmpty {
                    Text(note).mbText(.caption, color: noteTint)
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: MB.Space.s)
            if let wage {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(wage).mbText(.rowFigure, color: MB.ink).lineLimit(1)
                    Text("a month").mbText(.caption, color: MB.inkFaint)
                }
            }
            if chevron { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct TeamGroup<Content: View, Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                trailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension TeamGroup where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

struct TeamAction: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            Text(title)
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .small))
    }
}
