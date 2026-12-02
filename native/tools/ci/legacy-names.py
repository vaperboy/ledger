#!/usr/bin/env python3
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parents[2] / "App"
NAMES = [
    "Theme", "TextStep", "TextStepStyle", "OutsidePalette", "outsidePalette", "LiquidGlass", "GlassGroup", "GlassSurface",
    "PressableStyle", "SoundCues", "SoundCue", "Glyph", "GlyphView", "LedgerGlyph", "LedgerIcon", "IconCircle", "RedBubble",
    "AppHeader", "AppScreen", "appScreen", "StatStrip", "CardRow", "ActionTile", "ChoiceCard", "SegmentedPill", "SharpTable",
    "QuietButton", "SmallOutlineButton", "LedgerSection", "ListRow", "GoldButtonStyle", "QuietButtonStyle", "KeyFigures",
    "LedgerBackdrop", "LedgerBackground", "ledgerBackground", "LedgerScreen", "ledgerScreen", "ValueRow", "AmountField",
    "SectionTabs", "RateBar", "SegmentedChoice", "LedgerButtonSize", "PrimaryButtonStyle", "SecondaryButtonStyle",
    "TertiaryButtonStyle", "PlainTextButtonStyle", "ImportantButtonStyle", "PrimaryAction", "PopupFooter", "PopupActionBar",
    "InlineMessage", "CenterSheetFrame", "CenterSheetSize", "centerSheetTitle", "centerSheetLocked", "GamePopup", "PopupTone",
    "PopupCategory", "PopupLayout", "PopupGlass", "PopupVariant", "PopupRole", "PopupRow", "PopupBody", "PopupSection",
    "popupText", "PopupHost", "PopupHostLayer", "PopupQueue", "PopupPriority", "PopupStack", "PopupSizing", "PopupOptionButton",
    "hostedPopup", "LedgerField", "ConfettiBurst", "ScrollScreen", "FixedScreen", "HeldValue", "ArrowAmount", "ChangeNote",
    "StockArrow", "LiveSparkline", "LedgerSlider", "LedgerSwitch", "LedgerToggleStyle", "StepperPill", "TypedPriceField",
    "InfoSheetButton", "LedgerRow", "FigureRow", "ProgressLine", "EmptyState", "LoadingState", "NoteCard", "AcctPill",
    "AcctSearchField", "AcctNotice", "SettingsTableRow", "EntityCard", "MoreChevron", "TinyButtonStyle", "RoleScopeBadge",
    "PeopleSheet", "SegmentPager", "ThumbnailView", "ThumbSpec", "NewMarker", "MarkerBudget", "CoachMarks", "GuideMarkView",
    "LockedBlock", "MarketTradeFlow", "Hairline", "textStyle", "capsLabel", "glassSurface", "liquidGlass", "insideCard",
    "insidePopup", "containerInk", "CountedFigure",
]
WORD = re.compile(r"(?<![A-Za-z0-9_])(" + "|".join(NAMES) + r")(?![A-Za-z0-9_])")

def code_only(text):
    keep_lines = lambda m: "\n" * m.group(0).count("\n")
    text = re.sub(r"/\*.*?\*/", keep_lines, text, flags=re.S)
    text = re.sub(r'"""(.*?)"""', keep_lines, text, flags=re.S)
    text = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', text)
    return re.sub(r"//[^\n]*", "", text)

hits = []
for path in sorted(ROOT.rglob("*.swift")):
    for n, line in enumerate(code_only(path.read_text(encoding="utf-8")).splitlines(), 1):
        for m in WORD.finditer(line):
            hits.append(f"{path.relative_to(ROOT.parent.parent)}:{n}: old design kit name {m.group(1)}")
for h in hits:
    print(h)
print(f"{len(hits)} old design kit names")
sys.exit(1 if hits else 0)
