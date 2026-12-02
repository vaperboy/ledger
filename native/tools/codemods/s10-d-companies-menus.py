import re
import sys

ROOT = sys.argv[1]

PLAIN = [
    ("""                    Picker("Endowment", selection: $endowment) {
                        ForEach(Array(steps.enumerated()), id: \\.offset) { n, v in Text(cur.tidyShort(v)).tag(n) }
                    }.pickerStyle(.segmented)""",
     """                    MBSegmented(selection: $endowment, items: Array(steps.indices), title: { cur.tidyShort(steps[$0]) }, label: "Endowment")""",
     "GivingView.swift"),
    ("""                Menu {
                    ForEach(places, id: \\.key) { p in Button(p.name) { placeKey = p.key } }
                } label: { Text("\\(current.name)  ⌄").mbText(.caption, color: MB.brass) }""",
     """                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: MB.Space.xs) {
                        ForEach(places, id: \\.key) { p in
                            MBChip(title: p.name, isSelected: p.key == current.key) { placeKey = p.key }
                        }
                    }
                }""",
     "GivingView.swift"),
    (""".appScreen(title: "Giving back", subtitle: "Gifts, sponsorships and your foundation", tab: .phone)""",
     """.mbScreen(title: "Giving back", subtitle: "Gifts, sponsorships and your foundation")""",
     "GivingView.swift"),
    ("""                Picker("City", selection: Binding(get: { cityID }, set: { newCity = $0 })) {
                    ForEach(cities) { c in
                        let n = summary.stores.filter { $0.cityName == c.name }.count
                        Text(c.name + (n > 0 ? " \\u{00B7} \\(n) \\(n == 1 ? "location" : "locations")" : "")).tag(c.id)
                    }
                }.pickerStyle(.menu)""",
     """                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: MB.Space.xs) {
                        ForEach(cities) { c in
                            let n = summary.stores.filter { $0.cityName == c.name }.count
                            MBChip(title: c.name + (n > 0 ? " \\u{00B7} \\(n) \\(n == 1 ? "location" : "locations")" : ""), isSelected: cityID == c.id) { newCity = c.id }
                        }
                    }
                }""",
     "ChainLocationViews.swift"),
    ("""                            Picker("Country", selection: Binding(get: { code }, set: { country = $0 })) { ForEach(countries) { Text("\\($0.flag) \\($0.name)").tag($0.code) } }.pickerStyle(.menu)""",
     """                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: MB.Space.xs) {
                                    ForEach(countries) { c in
                                        MBChip(title: "\\(c.flag) \\(c.name)", isSelected: code == c.code) { country = c.code }
                                    }
                                }
                            }""",
     "CompanyClub.swift"),
    ("""                        Menu {
                            ForEach(products.filter { $0.isOffered }) { p in
                                Button(p.name + (s.verified[p.id] != nil ? " (verified or in progress)" : "")) { verify(s.id, p) }
                            }
                        } label: {
                            Text("Verify")
                        }
                        .menuStyle(.button)
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .disabled(products.allSatisfy { !$0.isOffered })""",
     """                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: MB.Space.xs) {
                                ForEach(products.filter { $0.isOffered }) { p in
                                    MBChip(title: p.name + (s.verified[p.id] != nil ? " (verified or in progress)" : "")) { verify(s.id, p) }
                                }
                            }
                        }
                        .disabled(products.allSatisfy { !$0.isOffered })""",
     "CompanyFinanceBook.swift"),
    ("""        Menu {
            ForEach(rows) { r in
                Menu(r.title) {
                    ForEach(engine.chainSupplierChoices(chainID: summary.id, input: r.id)) { c in
                        Button("\\(c.name) · \\(c.using + c.wouldSwitch) of \\(c.total) stores can" + (c.cannot > 0 ? ", \\(c.cannot) cannot" : "")) { confirmRule(r, c) }
                    }
                }
            }
        } label: {
            Text("Set a chain-wide provider")
        }
        .menuStyle(.button)
        .buttonStyle(SecondaryButtonStyle(size: .compact, tint: MB.brass))""",
     """        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Set a chain-wide provider").mbText(.caption, color: MB.inkSoft)
            ForEach(rows) { r in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(r.title).mbText(.body, color: MB.ink)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: MB.Space.xs) {
                            ForEach(engine.chainSupplierChoices(chainID: summary.id, input: r.id)) { c in
                                MBChip(title: "\\(c.name) · \\(c.using + c.wouldSwitch) of \\(c.total) stores can" + (c.cannot > 0 ? ", \\(c.cannot) cannot" : "")) { confirmRule(r, c) }
                            }
                        }
                    }
                }
            }
        }""",
     "ChainSuppliers.swift"),
]

SORT_MENU = re.compile(r"    private var sortMenu: some View \{\n.*?\n        \.accessibilityLabel\(\"Sorted by \\\(sort\.rawValue\.lowercased\(\)\)\"\)\n    \}\n", re.S)

SORT_REPLACEMENT = """    private var sortMenu: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MB.Space.xs) {
                ForEach(Sort.allCases, id: \\.self) { option in
                    MBChip(title: option.rawValue, isSelected: sort == option) { sort = option }
                }
            }
        }
        .accessibilityLabel("Sorted by \\(sort.rawValue.lowercased())")
    }
"""

MORE_MENU = re.compile(r"    private var moreMenu: some View \{\n.*?\n    \}\n", re.S)

MORE_REPLACEMENT = """    private var moreMenu: some View {
        Button { moreOpen = true } label: {
            MBIconView(.more, size: MB.Icon.m, color: MB.inkSoft)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("More for " + line.name)
        .accessibilityIdentifier("chain-branch-\\(line.id)")
        .mbSheet(isPresented: $moreOpen) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Button(rulesOpen ? "Hide this store's own rules" : "This store's own rules") { moreOpen = false; onRules() }
                    .buttonStyle(MBQuietButtonStyle())
                if canLeave {
                    Button("Sell as a going concern\\u{2026}") { moreOpen = false; onSell() }
                        .buttonStyle(MBQuietButtonStyle())
                    Button("Close this branch\\u{2026}", role: .destructive) { moreOpen = false; onClose() }
                        .buttonStyle(MBQuietButtonStyle())
                }
            }
        }
    }
"""


def main():
    import os
    for dirpath, _, files in os.walk(ROOT):
        for name in files:
            if not name.endswith(".swift"):
                continue
            path = os.path.join(dirpath, name)
            text = open(path, encoding="utf-8").read()
            original = text
            for old, new, target in PLAIN:
                if target == name and old in text:
                    text = text.replace(old, new)
            if name == "CompaniesView.swift":
                text = SORT_MENU.sub(lambda m: SORT_REPLACEMENT, text)
            if name == "ChainLocationViews.swift":
                text = MORE_MENU.sub(lambda m: MORE_REPLACEMENT, text, count=1)
                text = text.replace("    var onClose: () -> Void\n", "    var onClose: () -> Void\n    @State var moreOpen = false\n", 1)
            if text != original:
                open(path, "w", encoding="utf-8").write(text)


if __name__ == "__main__":
    main()
