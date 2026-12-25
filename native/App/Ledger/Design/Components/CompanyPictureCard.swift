import SwiftUI
import GameCore
import Simulation

extension CompanyFace {
    @MainActor static func of(_ e: GameEngine, _ co: Company) -> CompanyFace {
        let identity: CompanyIdentity = CompanyIdentity.mine(e, co)
        let style = e.companyStyle(companyID: co.id)
        let detail: String = [identity.trade, identity.city].filter { (t: String) -> Bool in !t.isEmpty }.joined(separator: " in ")
        return CompanyFace(name: co.name, detail: detail, tradeID: co.type, logoID: e.companyLogoID(companyID: co.id), hue: style.theme,
                           mark: style.badge, backdropID: e.companyBackdrop(companyID: co.id), rating: "")
    }
}

struct CompanyPictureCard: View {
    var face: CompanyFace
    var height: CGFloat
    var slim: Bool = false
    var note: String = ""
    var chevron: Bool = false
    var outlined: Bool = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let palette: CompanyPalette = CompanyPalette.of(hue: face.hue, tradeID: face.tradeID)
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        content
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: height, alignment: slim ? .leading : .bottomLeading)
            .background {
                ZStack {
                    Color(hex: palette.bottom)
                    CompanyBackdrop(backdropID: face.backdropID, tradeID: face.tradeID, still: true)
                    LinearGradient(colors: [Color(hex: LookContrast.ground, opacity: slim ? 0.66 : 0.2), Color(hex: LookContrast.ground, opacity: 0.86)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(outlined ? MB.brass : Color.clear, lineWidth: MB.Stroke.icon))
            .contentShape(shape)
    }

    @ViewBuilder private var content: some View {
        if slim {
            HStack(spacing: MB.Space.m) {
                logo(56)
                words(.cardTitle)
                Spacer(minLength: MB.Space.s)
                tail
            }
        } else {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                logo(64)
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline, spacing: MB.Space.s) {
                    words(.pageTitle)
                    Spacer(minLength: MB.Space.s)
                    tail
                }
            }
        }
    }

    private func logo(_ size: CGFloat) -> some View {
        LogoTile(logoID: face.logoID, tradeID: face.tradeID, hue: face.hue, mark: face.mark, size: size)
    }

    private func words(_ role: MBTextRole) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(face.name).mbText(role, color: MB.ink).lineLimit(2).minimumScaleFactor(0.7)
            Text(face.detail).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if type.isAccessibilitySize && !note.isEmpty { Text(note).mbText(.bodyStrong, color: MB.ink) }
        }
    }

    @ViewBuilder private var tail: some View {
        if !note.isEmpty && !type.isAccessibilitySize { Text(note).mbText(.bodyStrong, color: MB.ink) }
        if chevron { MBIconView(.chevron, size: MB.Icon.s, color: MB.ink) }
    }
}

struct CompanyFact: Identifiable {
    var value: String
    var label: String
    var tone: Color? = nil
    var id: String { label }
}

struct CompanyFacts: View {
    var facts: [CompanyFact]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        layout {
            ForEach(facts) { (f: CompanyFact) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(f.value).mbText(.cardTitle, color: f.tone ?? MB.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text(f.label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
