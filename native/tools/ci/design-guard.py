#!/usr/bin/env python3
"""Fails when the app source uses a one-off font, colour, corner, spacing or a retired API instead of the design tokens."""
import argparse, pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parents[1] / "App" / "Ledger"
DEFAULT_ALLOW = HERE / "design-guard-allow.txt"

# (rule id, pattern, paths where the pattern is allowed; a path ending in "/" is a folder)
RULES = [
    ("font-system", r"\bFont\.system\(|\.font\(\s*\.system\(|\.system\(size:", ["Design/Icons/MBIcon.swift"]),
    ("font-custom", r"\bFont\.custom\(|UIFont\(name:|UIFont\.systemFont\(", ["Design/Type/"]),
    ("font-design", r"design:\s*\.(serif|rounded|monospaced)", []),
    ("font-textstyle", r"\.font\(\s*\.(largeTitle|title|title2|title3|headline|subheadline|body|callout|footnote|caption|caption2)\b", []),
    ("color-hex", r"\bColor\(hex:", ["Design/"]),
    ("color-rgb", r"\bColor\(red:|UIColor\(red:|Color\(\.sRGB", ["Design/Tokens/"]),
    ("color-bw", r"\bColor\.(white|black)\b|\.(foregroundStyle|foregroundColor|fill|background|tint|stroke)\(\s*\.(white|black)\b", ["Design/"]),
    ("color-system", r"\bColor\.(red|green|blue|orange|yellow|purple|pink|gray|mint|teal|cyan|indigo|brown|primary|secondary)\b|\.(foregroundStyle|foregroundColor|tint)\(\s*\.(red|green|blue|orange|yellow|purple|pink|gray|primary|secondary)\b", []),
    ("radius-number", r"cornerRadius:\s*[0-9]", ["Design/"]),
    ("padding-number", r"\.padding\(\s*[0-9]|\.padding\(\s*\.[A-Za-z]+\s*,\s*[0-9]|\.padding\(\s*\[[^\]]*\]\s*,\s*[0-9]|EdgeInsets\(top:\s*[0-9]", ["Design/"]),
    ("spacing-number", r"spacing:\s*([1-9]|0\.[0-9]*[1-9])", ["Design/"]),
    ("shadow", r"\.shadow\(", ["Design/"]),
    ("blur", r"\.blur\(", ["Design/"]),
    ("material", r"\.(ultraThin|thin|regular|thick|ultraThick|bar)Material\b|\bMaterial\.", []),
    ("glass-layer", r"\.glassEffect\(|\bGlassEffectContainer\b", []),
    ("glass-effect", r"\.glassEffect\(|GlassEffectContainer", ["Design/Surfaces/", "Design/Components/"]),
    ("sf-symbol", r"\bImage\(systemName:|UIImage\(systemName:|systemImage:", ["Design/Icons/MBIcon.swift"]),
    ("image-load", r"UIImage\(named:|UIImage\(contentsOfFile:|preparingForDisplay\(\)", ["Design/Art/"]),
    ("animation-literal", r"withAnimation\(\s*\.|\.animation\(\s*\.(easeIn|easeOut|easeInOut|linear|spring|bouncy|smooth|snappy|interactiveSpring|interpolatingSpring|default)\b|\bAnimation\.(easeIn|easeOut|easeInOut|linear|spring|bouncy|smooth|snappy)\(", ["Design/Motion/"]),
    ("motion-timing", r"(?<![\w)\]])\.(easeIn|easeOut|easeInOut|linear|spring|bouncy|smooth|snappy|interactiveSpring|interpolatingSpring|timingCurve)\(|\bduration:\s*[0-9]|\.delay\(\s*[0-9]|MBMotion\.(timed|breathe|cycle|clock)\([^()]*\b[0-9]", ["Design/", "Core/", "LedgerApp.swift"]),
    ("haptic-api", r"UI(Impact|Notification|Selection)FeedbackGenerator|\.sensoryFeedback\(|CHHapticEngine", ["Design/Feel/"]),
    ("hold-control", r"MBHoldButton|MBHoldPhase|plainConfirm|askBelow(?!Step)|\"Hold to |Press and hold", []),
    ("sound-api", r"AudioServicesPlaySystemSound|AVAudioPlayer\(|AVAudioEngine\(", ["Design/Sound/"]),
    ("stock-control", r"\bToggle\(|\bPicker\(|\bMenu\s*[({]|\bStepper\(|\bSlider\(|\bProgressView\b|\bList\s*[({]|\.sheet\(|confirmationDialog\(|\bPasteButton\b|\bDisclosureGroup\b|\.swipeActions\(", []),
    ("motion-read", r"accessibilityReduceMotion|isReduceMotionEnabled|isLowPowerModeEnabled", ["Design/Motion/MBMotion.swift", "Design/ReduceMotionSource.swift"]),
    ("store-object", r"@EnvironmentObject\s+(private\s+)?var\s+store\b|\.environmentObject\(\s*store\s*\)", []),
    ("store-heading", r"\.(tell|show)\(\s*\"(Done|Problem)\"", []),
    ("drag-dismiss", r"navigationTransition\(|matchedTransitionSource\(|\bmbGrow\w*|\bmbTravel\w*|\bMBTravel\w*|\bMBGrow\w*|mbZoomNamespace|\.zoom\(sourceID|interactiveDismissDisabled\(false|UIPanGestureRecognizer\(", ["Design/Navigation/SwipeBack.swift", "Design/Motion/MBZoom.swift", "Design/Components/MBTabPages.swift"]),
    ("identity-draw", r"\bCompanyCrest\(|\bPlayerAvatar\(", ["Design/", "Features/Founding/", "Features/Franchise/", "Features/Suppliers/", "Features/Marketplace/PlayerDealsViews.swift", "Features/PlayerGroups/PlayerGroupsScreen.swift", "Features/Group/GroupEntityDeals.swift", "Features/Company/CarDealerBrand.swift", "Features/Reports/DayReportScreen.swift", "Features/Wardrobe/WardrobeBusinessPart.swift"]),
    ("fixed-surface", r"\.(fill|background)\(\s*MB\.(well|ground|groundDeep|cardFill|cardTop|cardBottom)\s*\)", ["Design/", "Features/Gallery/", "Features/Root/", "Features/Start/", "Features/Store/", "Features/Franchise/"]),
    ("legacy-name", r"\bTheme\.|\bTextStep\b|\.textStyle\(|\.capsLabel\(|\.popupText\(|\bHaptics\.|\bSoundCues?\b|\bOutsidePalette\b|\.outsideScreen\(|\.appScreen\(|\.ledgerBackground\(|\.centerSheet\(|\.confirmAction\(|\bPressableStyle\b|\bCountedFigure\b|\bLedgerGlyph\b|\bGlyphView\b|\bGlyph\.|\bEmptyState\(|\bLoadingState\(|\bNoteCard\(|\bAcctNotice\(|\bLockedBlock\b|\bLedgerField\(|\.glassSurface\(|\.elevation\(|\bMotion\.", []),
    ("percent-word", r"[0-9)\"] percent\b(?!age)", []),
    ("percent-by-hand", r"\)%[\"\s)]|[0-9]%\\\(|%%\"|NumberStyle\.home\.percent|\.percentPoints\(\s*[A-Za-z.]+\s*\*\s*100", []),
    ("money-by-hand", r"NumberStyle\.home\.grouped\(|\.currencyCode\s*\+|\+\s*\w+\.currencyCode|\.(display|short|priced|signedShort)\(|\\\(\w+\.country\.currencyCode\)|\.formatted\(\.currency|\.currency\(code:", ["Design/Type/MBMoneyFormat.swift"]),
]
GONE = [
    "Design/Theme.swift",
    "Design/OutsidePalettes.swift",
    "Design/AccountPalettes.swift",
    "Design/NewLook.swift",
    "Design/ButtonSystem.swift",
    "Design/Glass.swift",
    "Design/Components.swift",
    "Design/Motion.swift",
    "Design/MotionFinance.swift",
    "Design/OrgMotion.swift",
    "Design/Haptics.swift",
    "Design/SoundCues.swift",
    "Design/PopupStyle.swift",
    "Design/PopupSystem.swift",
    "Design/CenterSheet.swift",
    "Design/PopupHost.swift",
    "Design/PopupQueue.swift",
    "Design/PopupEntrance.swift",
    "Design/PopupSizing.swift",
    "Design/PopupStack.swift",
    "Design/PopupKit.swift",
    "Design/GamePopup.swift",
    "Design/ConfirmPopup.swift",
    "Design/PopupGallery.swift",
    "Design/Celebration.swift",
    "Design/ScreenKit.swift",
    "Design/ScreenBackdrop.swift",
    "Design/AppLaunchSplash.swift",
    "Design/CountedFigure.swift",
    "Design/HeldValue.swift",
    "Design/ArrowAmount.swift",
    "Design/LiveSparkline.swift",
    "Design/LedgerCharts.swift",
    "Design/LedgerSlider.swift",
    "Design/StepperPill.swift",
    "Design/ShopControls.swift",
    "Design/BudgetControls.swift",
    "Design/TypedPriceField.swift",
    "Design/InfoSheetButton.swift",
    "Design/FinanceKit.swift",
    "Design/PhoneKit.swift",
    "Design/MoreKit.swift",
    "Design/OverviewKit.swift",
    "Design/SystemKit.swift",
    "Design/SettingsTable.swift",
    "Design/GroupComponents.swift",
    "Design/StructureKit.swift",
    "Design/ListingKit.swift",
    "Design/TeamComponents.swift",
    "Design/SegmentPager.swift",
    "Design/TabPager.swift",
    "Design/CoachMarks.swift",
    "Design/GuideMarks.swift",
    "Design/NewMarker.swift",
    "Design/PlayerCard.swift",
    "Design/ProfileBadges.swift",
    "Design/UnlockKit.swift",
    "Design/DocumentViewer.swift",
    "Design/PerfLog.swift",
    "Design/BrandWords.swift",
    "Design/ThumbnailView.swift",
    "Features/Phone/OutsideChrome.swift",
    "Features/Cosmetics/CosmeticsUI.swift",
    "Features/Reports/MorningBriefing.swift",
    "Features/Reports/DayCloseView.swift",
    "Features/Home/HomeDecisionButtons.swift",
    "Features/Market/MarketTrade.swift",
    "Features/Market/MarketLegacy.swift",
    "Features/World/CivicHoldButton.swift",
    "Core/CustomTab.swift",
    "Core/CloudBackup.swift",
    "Assets.xcassets/HomeBackdrop.imageset",
    "Assets.xcassets/Store",
    "Assets.xcassets/Art",
]

PAGE_PATHS = [
    "Features/Home/", "Features/Group/", "Features/Company/EntityExpansion.swift", "Features/Company/ProjectTimelineViews.swift",
    "Features/Staff/TeamThinRow.swift", "Features/Staff/TeamRosterParts.swift", "Features/Staff/OpenPostRow.swift",
]
PAGE_COLOUR = re.compile(r"\bMB\.(ink|inkSoft|inkFaint|inkBright|brass\w*|litBrass|gain|loss|hair\w*|well|info|series\d|card(Fill|Top|Bottom|Hair)|"
                         r"selected\w*|buttonTint\w*|onGoldTop|pillTop|chromeTop|ground\w*)\b")
PALETTE_CALLS = re.compile(r"\b(mbText|MBInk|MBPageInk|MBIconView|palette\.ink|palette\.onPage|MBProgressBar|GoalLeadWell|MBFigureItem|OwnershipBar\.Segment|RailDraw|mbCard)\(")
PALETTE_VALUES = re.compile(r"\b(\w*[Tt]int)(\s*:\s*Color)?\s*[:=]\s*[^,()]*(,|$|(?=\)))|static func moodTint.*|case .*return MB\.\w+$|default: return MB\.\w+$")

def without_palette_calls(code):
    while True:
        found = PALETTE_CALLS.search(code)
        if not found:
            return code
        depth, at = 1, found.end()
        while at < len(code) and depth:
            depth += {"(": 1, ")": -1}.get(code[at], 0)
            at += 1
        code = code[:found.start()] + code[at:]

def fixed_page_colour(rel, code):
    if not any(rel == p or (p.endswith("/") and rel.startswith(p)) for p in PAGE_PATHS):
        return False
    rest = without_palette_calls(code)
    if rel == "Features/Staff/TeamThinRow.swift":
        rest = PALETTE_VALUES.sub("", rest)
    else:
        rest = re.sub(r"\b\w*[Tt]int(\s*:\s*Color)?\s*[:=][^,]*", "", rest)
    return bool(PAGE_COLOUR.search(rest))

def load_allow(path):
    entries = set()
    if path.exists():
        for raw in path.read_text(encoding="utf-8").splitlines():
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            rule, rel, text = (part.strip() for part in line.split("|", 2))
            entries.add((rule, rel, text))
    return entries

def scan(root, only):
    compiled = [(rid, re.compile(rx), allowed) for rid, rx, allowed in RULES]
    hits = []
    for path in sorted(root.rglob("*.swift")):
        rel = path.relative_to(root).as_posix()
        if only and not any(rel == o or rel.startswith(o.rstrip("/") + "/") for o in only):
            continue
        for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split("//", 1)[0]
            if not code.strip():
                continue
            text = " ".join(line.split())
            if fixed_page_colour(rel, code):
                hits.append(("page-colour", rel, n, text))
            for rid, rx, allowed in compiled:
                if rx.search(code) and not any(rel == a or (a.endswith("/") and rel.startswith(a)) for a in allowed):
                    hits.append((rid, rel, n, text))
    if not only:
        for rel in GONE:
            if (root / rel).exists():
                hits.append(("gone-file", rel, 0, "this file must not exist"))
    return hits

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", type=pathlib.Path, default=DEFAULT_ROOT)
    ap.add_argument("--allow", type=pathlib.Path, default=DEFAULT_ALLOW)
    ap.add_argument("--path", action="append", default=[], help="limit to a file or folder under the root (repeatable)")
    ap.add_argument("--count", action="store_true", help="print counts per rule and folder instead of each finding")
    args = ap.parse_args()
    only = [p.removeprefix("native/App/Ledger/") for p in args.path]
    allow = load_allow(args.allow)
    hits = scan(args.root, only)
    used = {(r, p, t) for r, p, _, t in hits if (r, p, t) in allow}
    findings = [h for h in hits if (h[0], h[1], h[3]) not in allow]
    stale = [] if only else sorted(allow - used)
    if args.count:
        counts = {}
        for rid, rel, _, _ in findings:
            key = (rid, "/".join(rel.split("/")[:2]))
            counts[key] = counts.get(key, 0) + 1
        for (rid, folder), c in sorted(counts.items()):
            print(f"{c:5d}  {rid:18s} {folder}")
    else:
        for rid, rel, n, text in findings:
            print(f"{rel}:{n}: [{rid}] {text}")
    for rid, rel, text in stale:
        print(f"stale allow entry: {rid} | {rel} | {text}")
    print(f"{len(findings)} findings, {len(stale)} stale allow entries")
    return 1 if findings or stale else 0

if __name__ == "__main__":
    sys.exit(main())
