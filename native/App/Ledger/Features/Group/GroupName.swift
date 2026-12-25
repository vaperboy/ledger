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
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBField(text: $name)
                    .accessibilityIdentifier("group-name-field")
                Text(problem ?? "Leave empty to use \(fallback).")
                    .mbText(.caption, color: problem == nil ? MB.inkSoft : MB.loss)
                    .fixedSize(horizontal: false, vertical: true)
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
