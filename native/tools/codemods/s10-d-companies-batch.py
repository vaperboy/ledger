import sys

ROOT = sys.argv[1]

EDITS = {
    "ChainView.swift": [
        ("if all.isEmpty { NoteCard(text: \"No location matches.\", glyph: Glyph.search) }",
         "if all.isEmpty { MBEmptyState.nothingFound(title: \"No location matches.\") }"),
        ("            .appScreen(title: sum.name, subtitle: subtitle(e, sum), tab: .group) {",
         "            .mbScreen(title: sum.name, subtitle: subtitle(e, sum)) {"),
        ("GlyphView(glyph: Glyph.search, size: 16, weight: 1.5, tint: MB.inkFaint)",
         "MBIconView(.magnifier, size: MB.Icon.s, color: MB.inkFaint)"),
        (".font(.system(size: 14))", ".mbText(.body)"),
        (".font(.system(size: 11.5))", ".mbText(.caption)"),
    ],
    "CompaniesView.swift": [
        ("""                EmptyState(glyph: Glyph.group, title: "No companies yet", message: "Pick a trade, see the full start-up cost, then decide.",
                           actionTitle: "Choose a trade", action: { store.push(.newCompany, on: .company) }, centered: false)""",
         """                MBEmptyState.nothingYet(title: "No companies yet", actionTitle: "Choose a trade", action: { store.push(.newCompany, on: .company) })"""),
    ],
    "CompanyCoverage.swift": [
        ("EmptyState(glyph: Glyph.home, title: \"This company no longer exists\")",
         "MBEmptyState.nothingFound(title: \"This company no longer exists\")"),
    ],
    "GrowthBrandResearch.swift": [
        ("EmptyState(glyph: Glyph.home, title: \"This company no longer exists\")",
         "MBEmptyState.nothingFound(title: \"This company no longer exists\")"),
    ],
    "ItemPriceSheet.swift": [
        ("""                    EmptyState(glyph: summary.service ? Glyph.opsWrench : Glyph.opsBox, title: "Nothing is on sale yet",
                               message: company.status == .open ? "Add what you sell." : "", centered: false)""",
         """                    MBEmptyState.nothingYet(title: company.status == .open ? "Nothing is on sale yet. Add what you sell." : "Nothing is on sale yet.")"""),
        ("EmptyState(glyph: Glyph.opsBox, title: \"This item no longer exists\")",
         "MBEmptyState.nothingFound(title: \"This item no longer exists\")"),
    ],
    "CompanyClub.swift": [
        ("withAnimation(.easeOut(duration: 0.15)) { lit = true }", "withAnimation(MBMotion.fade) { lit = true }"),
        ("withAnimation(.easeOut(duration: 0.2).delay(0.035 * Double(index))) { lit = true }",
         "withAnimation(MBMotion.enter.delay(MBMotion.stagger * Double(index))) { lit = true }"),
    ],
    "CompanyMainChart.swift": [
        (".animation(.easeInOut(duration: 0.25), value: v)", ".animation(MBMotion.fade, value: v)"),
    ],
    "GroupSupplierDirectory.swift": [
        (".animation(.easeInOut(duration: 0.15), value: sameForAll)", ".animation(MBMotion.fade, value: sameForAll)"),
    ],
    "PlayerGroupsScreen.swift": [
        (".animation(.easeInOut(duration: 0.15), value: name)", ".animation(MBMotion.fade, value: name)"),
    ],
    "EntityExpansion.swift": [
        ("withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }",
         "withAnimation(MBMotion.fade.repeatForever(autoreverses: true)) { pulse = true }"),
        (".frame(width: 14, height: 14).shadow(color: MB.glowHot, radius: 5)", ".frame(width: 14, height: 14)"),
    ],
    "FranchiseBrandsView.swift": [
        ("withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { pulse = true }",
         "withAnimation(MBMotion.fade.repeatForever(autoreverses: true)) { pulse = true }"),
    ],
    "EmpireKit.swift": [
        (".shadow(color: s.isYou ? MB.glowHot : .clear, radius: s.isYou ? 6 : 0)", ""),
    ],
    "TeamThinRow.swift": [
        ("static func moodTint(_ word: String, _ P: OutsidePalette) -> Color {", "static func moodTint(_ word: String) -> Color {"),
        ("Text(mood).foregroundColor(Self.moodTint(mood, P))", "Text(mood).foregroundColor(Self.moodTint(mood))"),
    ],
    "CompanyOverview.swift": [
        (".font(.system(size: size, weight: .medium, design: .serif))\n                    .mbTravelTarget(id: travelID, font: .system(size: size, weight: .medium, design: .serif))",
         ".mbText(.heroFigure)\n                    .mbTravelTarget(id: travelID)"),
        ("let t = Text(value.tidyText).font(.system(size: size, weight: .medium, design: .serif).monospacedDigit())",
         "let t = Text(value.tidyText).mbText(.heroFigure)"),
    ],
    "CompanyChain.swift": [
        (".font(.system(size: 15))", ".mbText(.body)"),
    ],
    "CarDealerBrand.swift": [],
    "ChainLocationViews.swift": [
        (".font(.system(size: 16, weight: .medium))", ".mbText(.body)"),
    ],
}

def main():
    import os
    missing = []
    for dirpath, _, files in os.walk(ROOT):
        for name in files:
            if name not in EDITS:
                continue
            path = os.path.join(dirpath, name)
            text = open(path, encoding="utf-8").read()
            for old, new in EDITS[name]:
                if old not in text:
                    missing.append((name, old[:70]))
                    continue
                text = text.replace(old, new)
            open(path, "w", encoding="utf-8").write(text)
    for item in missing:
        print("MISSING", item)

if __name__ == "__main__":
    main()
