import SwiftUI
import GameCore
import Businesses
import Simulation

struct ReminderPromptSheet: View {
    let close: () -> Void
    @Environment(GameStore.self) private var store

    private static let pictureSide: CGFloat = 44

    struct Example: Identifiable {
        var picture: Picture
        var title: String
        var text: String
        var id: String { title }

        enum Picture {
            case logo(MBArtKey?)
            case item(MBArtKey?)
            case face(AvatarLook)
        }
    }

    private var examples: [Example] {
        let engine: GameEngine? = store.engine
        let company: Company? = engine?.state.companies.first { (c: Company) -> Bool in c.status.isLive }
        let logo: MBArtKey? = company.flatMap { (c: Company) -> MBArtKey? in engine.map { TradeArt.crest(logoID: $0.companyLogoID(companyID: c.id), tradeID: c.type) } }
        let item: MBArtKey? = company.flatMap { (c: Company) -> MBArtKey? in
            engine?.data.catalog[c.type]?.equipment.first.map { TradeArt.equipment($0.id, tradeID: c.type) }
        }
        let rival: String? = engine?.dayRivals().first?.owner
        let seed: Int = (rival ?? "").unicodeScalars.reduce(0) { (sum: Int, s: Unicode.Scalar) -> Int in sum + Int(s.value) }
        let face = AvatarLook(face: AvatarParts.firstFace + seed % (AvatarParts.faceTones.count * AvatarParts.facesPerTone))
        return [
            Example(picture: .logo(logo), title: "\(company?.name ?? "A business") needs an answer", text: "A question is waiting for you."),
            Example(picture: .item(item), title: "Something of yours sold", text: "Your listing found a buyer."),
            Example(picture: .face(face), title: "\(rival ?? "A rival") passed you", text: "They are now one place above you.")
        ]
    }

    var body: some View {
        ZStack {
            LoadingBackdrop(playing: false, menuReady: true)
            VStack(spacing: MB.Space.m) {
                ScrollView {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        Text("Should we tell you when something happens?").mbText(.momentTitle, color: MB.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(examples) { (e: Example) in card(e) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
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

    private func card(_ e: Example) -> some View {
        HStack(spacing: MB.Space.m) {
            picture(e.picture)
                .frame(width: Self.pictureSide, height: Self.pictureSide)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(e.title).mbText(.name, color: MB.groundDeep).fixedSize(horizontal: false, vertical: true)
                Text(e.text).mbText(.caption, color: MB.groundDeep.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.ink).opacity(0.94)))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func picture(_ picture: Example.Picture) -> some View {
        switch picture {
        case .logo(let key):
            if let key { MBArt(key, contentMode: .fit) } else { MBIconView(.storefront, size: MB.Icon.l, color: MB.groundDeep) }
        case .item(let key):
            if let key { MBArt(key, contentMode: .fit) } else { MBIconView(.coinIn, size: MB.Icon.l, color: MB.groundDeep) }
        case .face(let look):
            AvatarHead(look: look, size: Self.pictureSide)
        }
    }
}
