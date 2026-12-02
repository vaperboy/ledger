import os
import re
import sys

ROOT = sys.argv[1]

TOKENS = {
    "ink": "MB.ink", "ivory": "MB.ink", "cream": "MB.ink",
    "inkSoft": "MB.inkSoft", "ivoryMuted": "MB.inkSoft",
    "inkFaint": "MB.inkFaint", "ivoryFaint": "MB.inkFaint", "ivoryDim": "MB.inkFaint",
    "loss": "MB.loss", "gain": "MB.gain", "caution": "MB.caution", "warn": "MB.caution",
    "gold": "MB.brass", "accent": "MB.brass",
    "line": "MB.hair", "hairline": "MB.hair", "border": "MB.hair",
    "inset": "MB.well",
    "windowInsets": "MB.windowInsets",
    "change": "MB.change", "tone": "MB.tone",
}

RADIUS = {"card": "card", "large": "card", "table": "card", "hero": "stage",
          "medium": "well", "row": "well", "small": "control"}

ICON = {"small": "s", "medium": "m", "large": "l"}

STEP_ROLE = {"display": "heroFigure", "title": "screenTitle", "figure": "cardFigure",
             "headline": "name", "body": "body", "caption": "caption", "label": "caption"}

NUMERIC_ROLE = {"headline": "rowFigure", "body": "rowFigure", "caption": "smallFigure",
                "display": "heroFigure", "figure": "cardFigure", "title": "screenTitle"}

PALETTE = {"P.ink": "MB.ink", "P.inkSoft": "MB.inkSoft", "P.inkFaint": "MB.inkFaint",
           "P.accent": "MB.brass", "P.accent2": "MB.brass", "P.loss": "MB.loss",
           "P.gain": "MB.gain", "P.warn": "MB.caution", "P.caution": "MB.caution",
           "P.line": "MB.hair", "P.hairline": "MB.hair", "P.inset": "MB.well"}

POPUP_ROLE = {"caption": ("caption", "MB.inkSoft"), "rowValue": ("rowFigure", "MB.ink"),
              "title": ("cardFigure", "MB.ink"), "effect": ("caption", "MB.brass")}

SPACE_BANDS = [(3.0, "xxs"), (5.0, "xs"), (9.0, "s"), (14.0, "m"), (18.0, "l"),
               (22.0, "page"), (36.0, "xl")]


def space_token(value):
    for limit, name in SPACE_BANDS:
        if value <= limit:
            return name
    return "xxl"


def split_args(text):
    parts, depth, current, quote = [], 0, "", False
    for ch in text:
        if ch == '"':
            quote = not quote
        if not quote:
            if ch in "([{":
                depth += 1
            elif ch in ")]}":
                depth -= 1
            elif ch == "," and depth == 0:
                parts.append(current.strip())
                current = ""
                continue
        current += ch
    if current.strip():
        parts.append(current.strip())
    return parts


def find_call_end(source, open_index):
    depth, i, quote = 0, open_index, False
    while i < len(source):
        ch = source[i]
        if ch == '"' and source[i - 1] != "\\":
            quote = not quote
        elif not quote:
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0:
                    return i
        i += 1
    return -1


def map_tokens(expr):
    for key, value in PALETTE.items():
        expr = re.sub(r"\b" + re.escape(key) + r"\b", value, expr)
    expr = re.sub(r"\bTheme\.Space\.margin\b", "MB.Space.page", expr)
    expr = re.sub(r"\bTheme\.Space\.(\w+)\b", r"MB.Space.\1", expr)
    expr = re.sub(r"\bTheme\.Icon\.(small|medium|large)\b", lambda m: "MB.Icon." + ICON[m.group(1)], expr)
    expr = re.sub(r"\bTheme\.Radius\.(\w+)\b", lambda m: "MB.Radius." + RADIUS.get(m.group(1), m.group(1)), expr)
    expr = re.sub(r"\bTheme\.(\w+)\b", lambda m: TOKENS.get(m.group(1), m.group(0)), expr)
    return expr


def text_style_replacement(args):
    step = args[0].replace(".", "").strip()
    role = STEP_ROLE.get(step, "body")
    color = None
    numeric = False
    weight = ""
    for arg in args[1:]:
        if arg.startswith("tint:"):
            color = map_tokens(arg[len("tint:"):].strip())
        elif arg.startswith("numeric:"):
            numeric = arg.split(":", 1)[1].strip() == "true"
        elif arg.startswith("weight:"):
            weight = arg.split(":", 1)[1].strip()
    if numeric and step in NUMERIC_ROLE:
        role = NUMERIC_ROLE[step]
    if step == "body" and weight in (".semibold", ".bold", ".heavy"):
        role = "bodyStrong"
    if color is None and step == "label":
        color = "MB.inkSoft"
    if color is None:
        return ".mbText(.%s)" % role
    return ".mbText(.%s, color: %s)" % (role, color)


def replace_calls(source, marker, build):
    out, pos = [], 0
    while True:
        start = source.find(marker, pos)
        if start < 0:
            out.append(source[pos:])
            break
        open_index = start + len(marker) - 1
        end = find_call_end(source, open_index)
        if end < 0:
            out.append(source[pos:])
            break
        inner = source[open_index + 1:end]
        out.append(source[pos:start])
        out.append(build(split_args(inner)))
        pos = end + 1
    return "".join(out)


def popup_replacement(args):
    role_name = args[0].replace(".", "").strip() if args else "caption"
    role, color = POPUP_ROLE.get(role_name, ("body", "MB.ink"))
    return ".mbText(.%s, color: %s)" % (role, color)


GLYPH_ICON = {"edit": "edit", "home": "home", "team": "team", "group": "group", "projects": "projects",
              "phone": "phone", "bank": "bank", "inbox": "inbox", "news": "newspaper", "stats": "stats",
              "goals": "flag", "world": "globe", "luxury": "diamond", "ventures": "rocket",
              "richList": "crown", "reports": "document", "achievements": "trophy", "settings": "settings",
              "hire": "plus", "market": "chartUp", "invest": "chartUp", "person": "person",
              "warning": "warning", "back": "back", "chevron": "chevron", "gym": "gym", "cafe": "cafe",
              "lock": "lock", "shopBag": "store", "check": "check", "close": "close", "search": "magnifier",
              "exit": "arrowRight", "people": "group", "opsBox": "forSale", "opsWrench": "wrench"}


def glyph_expression(expr):
    return re.sub(r"\bGlyph\.(\w+)\b", lambda m: "." + GLYPH_ICON.get(m.group(1), m.group(1)), expr)


def named_args(args):
    result = {}
    for arg in args:
        if ":" in arg:
            key, value = arg.split(":", 1)
            result[key.strip()] = value.strip()
    return result


def ledger_glyph_replacement(args):
    named = named_args(args)
    glyph = glyph_expression(named.get("glyph", ".person"))
    size = named.get("size", "MB.Icon.s")
    color = map_tokens(named.get("tint", "MB.inkSoft"))
    return "MBIconView(%s, size: %s, color: %s)" % (glyph, size, color)


def glyph_view_replacement(args):
    named = named_args(args)
    glyph = glyph_expression(named.get("glyph", ".person"))
    size = named.get("size", "MB.Icon.s")
    color = map_tokens(named.get("tint", "MB.inkSoft"))
    return "MBIconView(%s, size: %s, color: %s)" % (glyph, size, color)


def transform(source):
    source = replace_calls(source, ".textStyle(", text_style_replacement)
    source = replace_calls(source, ".popupText(", popup_replacement)
    source = replace_calls(source, "LedgerGlyph(", ledger_glyph_replacement)
    source = replace_calls(source, "GlyphView(", glyph_view_replacement)
    source = source.replace(".capsLabel()", ".mbText(.caption, color: MB.inkSoft)")
    source = re.sub(r"\.capsLabel\(([^()]*)\)", lambda m: ".mbText(.caption, color: MB.inkSoft)", source)
    source = source.replace("PressableStyle()", "MBPressStyle()")
    source = source.replace(".ledgerBackground()", "")
    source = source.replace(".environment(\\.outsidePalette, OutsidePalette.game)", "")
    source = re.sub(r"\.appScreen\(title:\s*([^,]+),\s*subtitle:\s*([^,)]+)(?:,\s*tab:\s*\.[a-z]+)?\)",
                    lambda m: ".mbScreen(title: %s, subtitle: %s)" % (m.group(1), m.group(2)), source)
    source = source.replace("Motion.quickAnimation", "MBMotion.fade")
    source = source.replace("Motion.revealAnimation", "MBMotion.enter")
    source = re.sub(r"Motion\.quick\([^()]*\)", "MBMotion.fade", source)
    source = source.replace("Motion.animate(", "withAnimation(")
    source = source.replace("Theme.accentWash", "MB.brassWash").replace("Theme.goldSelected", "MB.selectedTop")
    source = source.replace("Theme.surface", "MB.cardBottom")
    source = map_tokens(source)
    source = re.sub(r"(\bspacing:\s*)([0-9]+(?:\.[0-9]+)?)\b", spacing_replacement, source)
    source = re.sub(r"(\.padding\((?:\.[a-zA-Z]+,\s*)?)([0-9]+(?:\.[0-9]+)?)(\))", padding_replacement, source)
    return source


def spacing_replacement(match):
    value = float(match.group(2))
    if value == 0:
        return match.group(0)
    return match.group(1) + "MB.Space." + space_token(value)


def padding_replacement(match):
    value = float(match.group(2))
    if value == 0:
        return match.group(0)
    return match.group(1) + "MB.Space." + space_token(value) + match.group(3)


def main():
    changed = 0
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
                changed += 1
    print("changed files:", changed)


if __name__ == "__main__":
    main()
