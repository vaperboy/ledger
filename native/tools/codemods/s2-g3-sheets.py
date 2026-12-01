import pathlib
import re
import sys

SIZE_DETENT = {None: "fit", ".fit": "fit", ".fitBleed": "fit", ".fitFixed": "fit", ".tall": "full", ".tallBleed": "full"}
BLEED = {".fitBleed", ".tallBleed"}
ALLOWED = {"isPresented", "item", "title", "size", "category", "tone", "onDismiss"}
ARG = re.compile(r"^(\w+):(?!:)\s*(.*)$", re.S)


def close_index(s, open_index):
    depth = 0
    in_str = False
    j = open_index
    while j < len(s):
        c = s[j]
        if in_str:
            if c == "\\":
                j += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                return j
        j += 1
    raise SystemExit("unclosed argument list")


def split_top(s):
    parts = []
    depth = 0
    in_str = False
    start = 0
    j = 0
    while j < len(s):
        c = s[j]
        if in_str:
            if c == "\\":
                j += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif c == "," and depth == 0:
            parts.append(s[start:j])
            start = j + 1
        j += 1
    parts.append(s[start:])
    return [p.strip() for p in parts if p.strip()]


def rewrite_sheet(text, pos):
    head = text.index(".centerSheet(", pos)
    open_index = head + len(".centerSheet")
    close = close_index(text, open_index)
    inner = text[open_index + 1:close]
    args = {}
    for raw in split_top(inner):
        m = ARG.match(raw)
        if not m or m.group(1) not in ALLOWED:
            raise SystemExit("unexpected argument: " + raw[:60])
        args[m.group(1)] = m.group(2).strip()
    size = args.get("size")
    if size not in SIZE_DETENT:
        raise SystemExit("unexpected size: " + str(size))
    if "isPresented" in args:
        parts = ["isPresented: " + args["isPresented"]]
    elif "item" in args:
        parts = ["item: " + args["item"]]
    else:
        raise SystemExit("no presentation binding")
    if "title" in args:
        parts.append("title: " + args["title"])
    parts.append("detent: ." + SIZE_DETENT[size])
    if size in BLEED:
        parts.append("bleed: true")
    if "onDismiss" in args:
        parts.append("onDismiss: " + args["onDismiss"])
    replacement = ".mbSheet(" + ", ".join(parts) + ")"
    text = text[:head] + replacement + text[close + 1:]
    return text, head + len(replacement)


def transform(text):
    text = text.replace(".confirmAction(", ".mbConfirm(")
    text = text.replace(".centerSheetTitle(", ".mbSheetTitle(")
    text = text.replace(".centerSheetLocked(", ".mbSheetLocked(")
    text = text.replace(".popupFooter {", ".mbSheetFooter {")
    pos = 0
    while True:
        found = text.find(".centerSheet(", pos)
        if found < 0:
            break
        text, pos = rewrite_sheet(text, found)
    return text


def main():
    for name in sys.argv[1:]:
        path = pathlib.Path(name)
        original = path.read_text()
        updated = transform(original)
        if updated != original:
            path.write_text(updated)
            print("changed " + name)


if __name__ == "__main__":
    main()
