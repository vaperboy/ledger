import SwiftUI
import GameCore
import Simulation

struct GroupNameButton: View {
    var name: String
    @State private var editing = false

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            editing = true
        } label: {
            HStack(spacing: MB.Space.xs) {
                Text(name).mbText(.body, color: .white).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                MBIconView(.edit, size: MB.Icon.s, color: .white)
            }
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(name)
        .accessibilityHint("Renames the group")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("group-name")
        .groupRename(isPresented: $editing)
    }
}

struct GroupNameRow: View {
    var name: String
    @State private var editing = false

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            editing = true
        } label: {
            MBRow(title: name, subtitle: "Your group name", chevron: true, leading: {
                MBIconView(.group, size: MB.Icon.m, color: MB.brass)
            }, trailing: { EmptyView() })
            .padding(.horizontal, MB.Space.l)
        }
        .buttonStyle(MBPressStyle())
        .mbCard()
        .accessibilityIdentifier("profile-group-name")
        .groupRename(isPresented: $editing)
    }
}

enum GroupNameWords {
    static func title(typed: String, problem: String?) -> String {
        if problem != nil { return "That name does not work." }
        return typed.isEmpty ? "Empty works too." : "What is your group called?"
    }

    static func line(typed: String, problem: String?) -> String {
        if problem != nil { return "The old name stays until you save a new one." }
        return typed.isEmpty ? "Then your group takes your own name." : "The name stands on Group, Home and your Profile."
    }
}

private struct GroupNamePlaque: View {
    var name: String

    var body: some View {
        Text(name)
            .mbText(.cardTitle, color: MB.ink)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
            .mbWell()
            .accessibilityHidden(true)
    }
}

private struct GroupRenameHost: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(GameStore.self) private var store
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .mbSheet(isPresented: $isPresented, title: "Group name", detent: .page) { card }
            .onChange(of: isPresented) { _, now in if now { name = store.engine.map { (e: GameEngine) -> String in e.hasOwnGroupName ? e.groupName : "" } ?? "" } }
    }

    @ViewBuilder private var card: some View {
        if let e = store.engine {
            let clean: String = GroupNaming.clean(name)
            let problem: String? = clean.isEmpty ? nil : GroupNaming.problem(with: clean)
            let fallback: String = GroupNaming.defaultName(playerName: e.state.player.name)
            let current: String = e.groupName
            VStack(alignment: .leading, spacing: MB.Space.s) {
                GroupNamePlaque(name: problem != nil ? current : (clean.isEmpty ? fallback : clean))
                Text(GroupNameWords.title(typed: clean, problem: problem)).mbText(.cardTitle, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(GroupNameWords.line(typed: clean, problem: problem)).mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                MBField(text: $name, placeholder: "Your group name")
                    .accessibilityIdentifier("group-name-field")
                Text(problem ?? "Leave empty to use \(fallback).")
                    .mbText(.caption, color: problem == nil ? MB.inkSoft : MB.loss)
                    .fixedSize(horizontal: false, vertical: true)
                Text("now " + current).mbText(.caption, color: MB.inkSoft)
            }
            .mbSheetFooter {
                Button("Save") { MBHaptics.play(.tick); save(clean) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(problem != nil)
                    .accessibilityIdentifier("group-name-save")
            }
        }
    }

    private func save(_ clean: String) {
        isPresented = false
        if case .refused(let why)? = store.act({ (g: inout GameEngine) -> SettingResult in g.setGroupName(clean) }) {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        }
    }
}

extension View {
    func groupRename(isPresented: Binding<Bool>) -> some View {
        modifier(GroupRenameHost(isPresented: isPresented))
    }
}
