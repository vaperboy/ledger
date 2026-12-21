import pathlib, subprocess, sys, tempfile, unittest

SCRIPT = pathlib.Path(__file__).resolve().parent / "design-guard.py"

BAD_LINES = {
    "font-system": 'Text("a").font(.system(size: 12))',
    "font-custom": 'Text("a").font(Font.custom("X", size: 3))',
    "font-design": 'let f = Font.mb(design: .serif)',
    "font-textstyle": 'Text("a").font(.headline)',
    "color-hex": 'let c = Color(hex: 0xFFFFFF)',
    "color-rgb": 'let c = Color(red: 1, green: 0, blue: 0)',
    "color-bw": 'let c = Color.white',
    "color-system": 'Text("a").foregroundStyle(.red)',
    "radius-number": 'let s = RoundedRectangle(cornerRadius: 12)',
    "padding-number": 'Text("a").padding(.horizontal, 20)',
    "spacing-number": 'VStack(spacing: 6) {}',
    "shadow": 'Text("a").shadow(radius: 2)',
    "blur": 'Text("a").blur(radius: 2)',
    "material": 'Text("a").background(.ultraThinMaterial)',
    "glass-effect": 'Text("a").glassEffect(.regular)',
    "sf-symbol": 'let i = Image(systemName: "x")',
    "image-load": 'let i = UIImage(named: "x")',
    "animation-literal": 'withAnimation(.easeOut) {}',
    "haptic-api": 'let g = UIImpactFeedbackGenerator()',
    "sound-api": 'AudioServicesPlaySystemSound(1)',
    "stock-control": 'Toggle("x", isOn: $b)',
    "motion-read": '@Environment(\\.accessibilityReduceMotion) var rm',
    "store-object": '@EnvironmentObject var store: GameStore',
    "store-heading": 'store.tell("Done", "x")',
    "identity-draw": 'let c = CompanyCrest(art: nil, size: .s44, label: "")',
    "legacy-name": 'let c = Theme.ink',
}


class DesignGuardTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.tmp.name)
        (self.root / "Features").mkdir()
        (self.root / "Design" / "Icons").mkdir(parents=True)
        (self.root / "Features" / "Bad.swift").write_text("\n".join(list(BAD_LINES.values()) + ["Motion.sleep(1)"]) + "\n", encoding="utf-8")
        (self.root / "Design" / "Icons" / "MBIcon.swift").write_text('Image(systemName: "x")\n', encoding="utf-8")
        (self.root / "Features" / "Good.swift").write_text("MBMotion.sleep(1)\nlet g = MBGlyph.coin\nVStack(spacing: 0) {}\n// Color(hex: 1)\n", encoding="utf-8")
        self.allow = self.root / "allow.txt"
        self.allow.write_text("", encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def run_guard(self):
        result = subprocess.run([sys.executable, str(SCRIPT), "--root", str(self.root), "--allow", str(self.allow)], capture_output=True, text=True)
        return result.returncode, result.stdout

    def testEveryRuleFires(self):
        code, out = self.run_guard()
        self.assertEqual(code, 1)
        for rid in BAD_LINES:
            self.assertIn(f"[{rid}]", out, rid)

    def testAllowedPlaceIsQuiet(self):
        _, out = self.run_guard()
        self.assertFalse(any("Design/Icons/MBIcon.swift" in line and "[sf-symbol]" in line for line in out.splitlines()))

    def testGoodFileIsQuiet(self):
        _, out = self.run_guard()
        self.assertNotIn("Features/Good.swift", out)

    def testAllowEntrySuppresses(self):
        self.allow.write_text('# reason\nstock-control | Features/Bad.swift | Toggle("x", isOn: $b)\n', encoding="utf-8")
        _, out = self.run_guard()
        self.assertNotIn("[stock-control]", out)
        self.assertNotIn("stale allow entry", out)

    def testStaleEntryFails(self):
        self.allow.write_text('# reason\nstock-control | Features/Bad.swift | Toggle("gone")\n', encoding="utf-8")
        code, out = self.run_guard()
        self.assertIn("stale allow entry", out)
        self.assertEqual(code, 1)


if __name__ == "__main__":
    unittest.main()
