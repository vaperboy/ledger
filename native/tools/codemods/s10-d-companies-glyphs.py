import os
import re
import sys

ROOT = sys.argv[1]

GLYPH_ICON = {"edit": "edit", "home": "home", "team": "team", "group": "group", "projects": "projects",
              "phone": "phone", "bank": "bank", "inbox": "inbox", "news": "newspaper", "stats": "stats",
              "goals": "flag", "world": "globe", "luxury": "diamond", "ventures": "rocket",
              "richList": "crown", "reports": "document", "achievements": "trophy", "settings": "settings",
              "hire": "plus", "market": "chartUp", "invest": "chartUp", "person": "person",
              "warning": "warning", "back": "back", "chevron": "chevron", "gym": "gym", "cafe": "cafe",
              "lock": "lock", "shopBag": "store", "check": "check", "close": "close", "search": "magnifier",
              "exit": "arrowRight", "people": "group", "opsBox": "forSale", "opsWrench": "wrench"}

EXACT = [
    ("""                CardRow(glyph: Glyph.settings, title: "Chain rules", subtitle: "Prices, ordering, pay and marketing for every store")""",
     """                MBRow(title: "Chain rules", subtitle: "Prices, ordering, pay and marketing for every store", chevron: true, leading: { MBIconView(.settings, size: MB.Icon.m, color: MB.inkSoft) }, trailing: { EmptyView() })"""),
    ("""                        IconCircle(glyph: Glyph.achievements, size: 34)""",
     """                        MBIconView(.trophy, size: MB.Icon.m, color: MB.brass).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)"""),
    ("""                        CardRow(glyph: Glyph.achievements, title: "The board has \\(boardItems) \\(boardItems == 1 ? "item" : "items") to decide", subtitle: "Approve or decline at the board.", badge: boardItems)""",
     """                        MBRow(title: "The board has \\(boardItems) \\(boardItems == 1 ? "item" : "items") to decide", subtitle: "Approve or decline at the board.", chevron: true, leading: { MBIconView(.trophy, size: MB.Icon.m, color: MB.inkSoft) }, trailing: { RedBubble(count: boardItems, size: .small) })"""),
    ("""    private func line(_ title: String, _ sub: String, glyph: String, tint: Color) -> some View {""",
     """    private func line(_ title: String, _ sub: String, icon: MBIcon, tint: Color) -> some View {"""),
    ("""                IconCircle(glyph: glyph, size: 34, tint: tint)""",
     """                MBIconView(icon, size: MB.Icon.m, color: tint).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)"""),
    ("""                                ThumbnailView(kind: .trade, key: c.type, size: 34, glyph: Glyph.home)""",
     """                                MBIconView(.home, size: MB.Icon.m, color: MB.inkSoft).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)"""),
    ("""                ThumbnailView(kind: .trade, key: tradeID, size: 40, glyph: Glyph.home)""",
     """                MBIconView(.home, size: MB.Icon.m, color: MB.inkSoft).frame(width: 40, height: 40).mbWell(radius: MB.Radius.control)"""),
    ("""                ThumbnailView(kind: .trade, key: it.name, size: 36, shape: .square, glyph: it.isService ? Glyph.opsWrench : Glyph.opsBox)""",
     """                MBIconView(it.isService ? .wrench : .forSale, size: MB.Icon.m, color: MB.inkSoft).frame(width: 36, height: 36).mbWell(radius: MB.Radius.slot)"""),
    ("""                    IconCircle(glyph: on ? Glyph.check : Glyph.ring, size: 36, tint: on ? MB.brass : MB.inkFaint)""",
     """                    MBIconView(on ? .check : .minus, size: MB.Icon.m, color: on ? MB.brass : MB.inkFaint).frame(width: 36, height: 36).mbWell(radius: MB.Radius.control)"""),
    ("""                    IconCircle(glyph: Glyph.exit, size: 34, tint: MB.loss)""",
     """                    MBIconView(.arrowRight, size: MB.Icon.m, color: MB.loss).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)"""),
    ("""        var glyph: String
        var row: ManagementRow""",
     """        var row: ManagementRow"""),
    ("""                    IconCircle(glyph: Glyph.warning, size: 34, tint: MB.caution)""",
     """                    MBIconView(.warning, size: MB.Icon.m, color: MB.caution).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)"""),
    ("""            IconCircle(glyph: Glyph.hire, size: size, tint: MB.inkSoft)""",
     """            MBIconView(.plus, size: MB.Icon.m, color: MB.inkSoft).frame(width: size, height: size).mbWell(radius: MB.Radius.control)"""),
    ("""                        IconCircle(glyph: Glyph.achievements, size: 34)""",
     """                        MBIconView(.trophy, size: MB.Icon.m, color: MB.brass).frame(width: 34, height: 34).mbWell(radius: MB.Radius.control)"""),
    ("""                Image(systemName: sv.active ? "checkmark.circle.fill" : "circle").foregroundStyle(sv.active ? MB.ink : MB.inkFaint)""",
     """                MBIconView(sv.active ? .check : .minus, size: MB.Icon.s, color: sv.active ? MB.ink : MB.inkFaint)"""),
    ("""Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(MB.inkFaint).accessibilityHidden(true)""",
     """MBIconView(.sort, size: MB.Icon.s, color: MB.inkFaint).accessibilityHidden(true)"""),
    ("""Image(systemName: showMore ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(MB.inkFaint)""",
     """MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint).rotationEffect(.degrees(showMore ? -90 : 90))"""),
    ("""let label = ctx.resolve(Text(name).font(.system(size: MBTextRole.micro.size)).foregroundColor(MB.inkFaint))""",
     """let label = ctx.resolve(Text(name).font(MBFont.font(.micro, .large)).foregroundColor(MB.inkFaint))"""),
    ("""                CardRow(glyph: Glyph.group, title: "Open the chain", subtitle: "All stores compared, chain rules, chain and regional managers, board, new stores · \\(summary.reach.label)",
                        value: cur.tidyShort(summary.profit) + " / mo", valueTint: summary.profit < 0 ? MB.loss : MB.ink)""",
     """                MBRow(title: "Open the chain", subtitle: "All stores compared, chain rules, chain and regional managers, board, new stores · \\(summary.reach.label)", chevron: true, leading: { MBIconView(.group, size: MB.Icon.m, color: MB.inkSoft) }, trailing: { Text(cur.tidyShort(summary.profit) + " / mo").mbText(.rowFigure, color: summary.profit < 0 ? MB.loss : MB.ink) })"""),
    ("""            LedgerRow(leading: .glyph(Glyph.lock), leadingTint: MB.inkFaint, title: "Research", subtitle: lock.reason, valueNote: "Locked",
                      lineLimit: 1, identifier: "sales-research") { store.show(lock.reason, tone: "n") }""",
     """            Button { store.show(lock.reason, tone: "n") } label: {
                MBRow(title: "Research", subtitle: lock.reason, leading: { MBIconView(.lock, size: MB.Icon.m, color: MB.inkFaint) }, trailing: { Text("Locked").mbText(.caption, color: MB.inkFaint) })
            }.buttonStyle(MBPressStyle())"""),
    ("""        return LedgerRow(leading: .glyph(Glyph.stats), leadingTint: MB.inkSoft, title: "Research",
                         valueNote: value, valueNoteTint: waiting > 0 ? MB.gain : nil, identifier: "sales-research") { open = true }""",
     """        return Button { open = true } label: {
            MBRow(title: "Research", leading: { MBIconView(.stats, size: MB.Icon.m, color: MB.inkSoft) }, trailing: { Text(value).mbText(.caption, color: waiting > 0 ? MB.gain : MB.inkSoft) })
        }.buttonStyle(MBPressStyle())"""),
]

MORE_HEADER = re.compile(r"MoreHeader\(glyph: Glyph\.(\w+), title: (\"[^\"]*\"),\s*blurb: (\"[^\"]*\")\)")
OUT_EMPTY = re.compile(r"EmptyState\(glyph: Glyph\.home, title: (\"[^\"]*\")\)")
OUT_EMPTY_ANY = re.compile(r"EmptyState\(glyph: Glyph\.(\w+), title: (\"[^\"]*\")\)")
OPSYMBOL_SUBS = [
    (re.compile(r"OrgNode\(id: (\"[^\"]*\"|\"[^\"]*\" \+ [^,]+), glyph: Glyph\.\w+, "), lambda m: "OrgNode(id: %s, " % m.group(1)),
    (re.compile(r"\.font\(\.caption2\)\.foregroundStyle\((MB\.\w+)\)"), r".mbText(.micro, color: \1)"),
    (re.compile(r"\.font\(\.caption\)\.foregroundStyle\((MB\.\w+)\)"), r".mbText(.caption, color: \1)"),
    (re.compile(r"\.font\(\.caption2\)\.foregroundStyle\((MB\.\w+)\)"), r".mbText(.micro, color: \1)"),
    (re.compile(r"ThumbnailView\(kind: \.trade, key: [^,]+, size: (\d+), glyph: Glyph\.(\w+)\)"),
     lambda m: "MBIconView(.%s, size: MB.Icon.m, color: MB.inkSoft).frame(width: %s, height: %s).mbWell(radius: MB.Radius.control)" % (GLYPH_ICON.get(m.group(2), m.group(2)), m.group(1), m.group(1))),
    (re.compile(r"glyph: Glyph\.(\w+)"), lambda m: "icon: ." + GLYPH_ICON.get(m.group(1), m.group(1))),
]


def more_header(match):
    icon = GLYPH_ICON.get(match.group(1), match.group(1))
    return (
        "VStack(alignment: .leading, spacing: MB.Space.xxs) {\n"
        "    HStack(spacing: MB.Space.m) {\n"
        "        MBIconView(.%s, size: MB.Icon.m, color: MB.brass)\n"
        "        Text(%s).mbText(.cardTitle)\n"
        "    }\n"
        "    Text(%s).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)\n"
        "}" % (icon, match.group(2), match.group(3))
    )


def empty_home(match):
    return "MBEmptyState.nothingFound(title: %s)" % match.group(1)


def empty_any(match):
    return "MBEmptyState.nothingFound(title: %s)" % match.group(2)


def transform(text):
    for old, new in EXACT:
        text = text.replace(old, new)
    text = MORE_HEADER.sub(more_header, text)
    text = OUT_EMPTY.sub(empty_home, text)
    text = OUT_EMPTY_ANY.sub(empty_any, text)
    for pattern, replacement in OPSYMBOL_SUBS:
        text = pattern.sub(replacement, text)
    return text


def main():
    for dirpath, _, files in os.walk(ROOT):
        for name in files:
            if not name.endswith(".swift"):
                continue
            path = os.path.join(dirpath, name)
            with open(path, encoding="utf-8") as handle:
                original = handle.read()
            updated = transform(original)
            if updated != original:
                with open(path, "w", encoding="utf-8") as handle:
                    handle.write(updated)


if __name__ == "__main__":
    main()
