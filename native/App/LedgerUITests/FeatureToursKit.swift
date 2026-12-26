import XCTest

enum TourStatus: String { case pass = "PASS", fail = "FAIL", skip = "SKIP" }

enum R {
    case pass(String = "")
    case fail(String)
    case skip(String)
    case waiting(String)
}

final class TourLogStore {
    static let shared = TourLogStore()
    struct Line { var status: TourStatus; var name: String; var reason: String }
    var lines: [Line] = []
    var notes: [String] = []
    var finished = false
    let path: String
    private var handle: FileHandle?

    init() {
        let env: String = ProcessInfo.processInfo.environment["TOUR_OUT"] ?? ""
        path = env.isEmpty ? NSTemporaryDirectory() + "tour-result.txt" : env
        let dir: String = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: path, contents: nil)
        handle = FileHandle(forWritingAtPath: path)
    }

    func append(_ s: String) {
        print(s)
        if let d = (s + "\n").data(using: .utf8) { handle?.seekToEndOfFile(); handle?.write(d) }
    }

    func record(_ status: TourStatus, _ name: String, _ reason: String) {
        let one: String = reason.replacingOccurrences(of: "\n", with: " ")
        lines.append(Line(status: status, name: name, reason: one))
        append("[\(status.rawValue)] \(name)" + (one.isEmpty ? "" : " :: " + one))
    }

    func note(_ s: String) {
        notes.append(s)
        append("[NOTE] " + s)
    }

    func summary() -> String {
        let p: Int = lines.filter { $0.status == .pass }.count
        let f: [Line] = lines.filter { $0.status == .fail }
        let s: [Line] = lines.filter { $0.status == .skip }
        var out: [String] = ["=== TOUR RESULT ==="]
        out.append("steps: \(lines.count)  pass: \(p)  fail: \(f.count)  skip: \(s.count)")
        for l in f { out.append("FAIL \(l.name) :: \(l.reason)") }
        for l in s { out.append("SKIP \(l.name) :: \(String(l.reason.prefix(100)))") }
        for n in notes.prefix(40) { out.append("NOTE \(n)") }
        out.append("=== END TOUR RESULT ===")
        return out.joined(separator: "\n")
    }

    @discardableResult
    func finish() -> String {
        let block: String = summary()
        if !finished { finished = true; append(block) }
        return block
    }
}

struct TourSig {
    var heads: [String]
    var back: Bool
    var tabs: [String]
    var text: String {
        let headText: String = heads.joined(separator: " | ")
        let backText: String = back ? " back" : " root"
        let tabText: String = tabs.isEmpty ? "" : " sel=" + tabs.joined(separator: ",")
        return "[" + headText + "]" + backText + tabText
    }
    func same(_ o: TourSig, strictText: Bool = true) -> Bool { back == o.back && tabs == o.tabs && (!strictText || heads == o.heads) }
}

final class TreeNode {
    let id: String
    let label: String
    let value: String
    let frame: CGRect
    let type: XCUIElement.ElementType
    let selected: Bool
    let enabled: Bool
    var children: [TreeNode] = []

    init(id: String, label: String, value: String, frame: CGRect, type: XCUIElement.ElementType, selected: Bool, enabled: Bool) {
        self.id = id
        self.label = label
        self.value = value
        self.frame = frame
        self.type = type
        self.selected = selected
        self.enabled = enabled
    }

    convenience init(_ s: XCUIElementSnapshot) {
        self.init(id: s.identifier, label: s.label, value: (s.value as? String) ?? "", frame: s.frame, type: s.elementType, selected: s.isSelected, enabled: s.isEnabled)
        children = s.children.map { (c: XCUIElementSnapshot) -> TreeNode in TreeNode(c) }
    }

    var count: Int { 1 + children.reduce(0) { (sum: Int, c: TreeNode) -> Int in sum + c.count } }

    func contains(_ kind: XCUIElement.ElementType) -> Bool { type == kind || children.contains { (c: TreeNode) -> Bool in c.contains(kind) } }

    var looksComplete: Bool { count >= 12 && contains(.button) }

    func windowFrames() -> [CGRect] {
        let own: [CGRect] = type == .window && frame.width >= 200 ? [frame] : []
        return own + children.flatMap { (c: TreeNode) -> [CGRect] in c.windowFrames() }
    }
}

enum HierarchyDump {
    static let line: NSRegularExpression = try! NSRegularExpression(pattern: "^([ \u{2192}]*)([A-Za-z][A-Za-z() ]*?), 0x[0-9a-fA-F]+(.*)$")
    static let axSuffix: NSRegularExpression = try! NSRegularExpression(pattern: " <(?:AX|App) element[^>]*>$")
    static let frame: NSRegularExpression = try! NSRegularExpression(pattern: "\\{\\{(-?[0-9.]+), (-?[0-9.]+)\\}, \\{(-?[0-9.]+), (-?[0-9.]+)\\}\\}")
    static let identifier: NSRegularExpression = try! NSRegularExpression(pattern: "identifier: '(.*?)'(?=, label: |, value: |, placeholderValue: |, Selected|, Disabled|, Focused|$)")
    static let label: NSRegularExpression = try! NSRegularExpression(pattern: "label: '(.*?)'(?=, value: |, placeholderValue: |, Selected|, Disabled|, Focused|$)")
    static let value: NSRegularExpression = try! NSRegularExpression(pattern: ", value: (.*?)(?=, placeholderValue: |, Selected(?:,|$)|, Disabled(?:,|$)|, Focused(?:,|$)|$)")
    static let selected: NSRegularExpression = try! NSRegularExpression(pattern: ", Selected(?:,|$)")
    static let disabled: NSRegularExpression = try! NSRegularExpression(pattern: ", Disabled(?:,|$)")

    static let types: [String: XCUIElement.ElementType] = [
        "Application": .application, "Window": .window, "Other": .other, "Button": .button, "StaticText": .staticText, "Image": .image,
        "Cell": .cell, "Link": .link, "Switch": .switch, "Toggle": .toggle, "TextField": .textField, "SecureTextField": .secureTextField,
        "TextView": .textView, "Slider": .slider, "ScrollView": .scrollView, "CollectionView": .collectionView, "Table": .table,
        "Toolbar": .toolbar, "NavigationBar": .navigationBar, "TabBar": .tabBar, "Alert": .alert, "Sheet": .sheet, "Icon": .icon
    ]

    static func capture(_ re: NSRegularExpression, _ s: String) -> [String] {
        let ns: NSString = s as NSString
        guard let m = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)) else { return [] }
        return (1..<max(1, m.numberOfRanges)).map { (i: Int) -> String in ns.substring(with: m.range(at: i)) }
    }

    static func found(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    static func node(_ raw: String) -> (indent: Int, node: TreeNode)? {
        let head: [String] = capture(line, raw)
        guard head.count == 3 else { return nil }
        let kind: String = head[1].split(separator: "(").first.map { (s: Substring) -> String in String(s).trimmingCharacters(in: .whitespaces) } ?? head[1]
        let rest: String = axSuffix.stringByReplacingMatches(in: head[2], options: [], range: NSRange(location: 0, length: (head[2] as NSString).length), withTemplate: "")
        let box: [CGFloat] = capture(frame, rest).compactMap { (s: String) -> CGFloat? in Double(s).map { (d: Double) -> CGFloat in CGFloat(d) } }
        let rect: CGRect = box.count == 4 ? CGRect(x: box[0], y: box[1], width: box[2], height: box[3]) : .zero
        let built: TreeNode = TreeNode(id: capture(identifier, rest).first ?? "", label: capture(label, rest).first ?? "", value: capture(value, rest).first ?? "",
                                       frame: rect, type: types[kind] ?? .other, selected: found(selected, rest), enabled: !found(disabled, rest))
        return (head[0].count, built)
    }

    static func parse(_ text: String) -> TreeNode? {
        var stack: [(indent: Int, node: TreeNode)] = []
        var root: TreeNode?
        for raw in text.components(separatedBy: "\n") {
            if raw.hasPrefix("Path to element") || raw.hasPrefix("Query chain") { break }
            guard let parsed = node(raw) else { continue }
            while let top = stack.last, top.indent >= parsed.indent { stack.removeLast() }
            if let parent = stack.last { parent.node.children.append(parsed.node) } else if root == nil { root = parsed.node }
            stack.append(parsed)
        }
        return root
    }
}

struct Hit {
    var id: String
    var label: String
    var value: String
    var frame: CGRect
    var type: XCUIElement.ElementType
    var selected: Bool
    var enabled: Bool
    var hScroll: Bool
    var inPane: Bool
    var clip: CGRect = .infinite
    var shown: CGRect { clip.isInfinite ? frame : frame.intersection(clip) }
    var name: String { id.isEmpty ? "'\(label.prefix(30))'" : id }
    var tappable: Bool { [.button, .cell, .link, .switch, .textField, .slider, .image, .staticText, .other].contains(type) }
}

class FeatureTourCase: XCTestCase {
    var app: XCUIApplication!
    let log = TourLogStore.shared
    var lastBefore: TourSig?
    var noteBefore = false
    static let runStart: Date = Date()
    var testDeadline: Date = Date().addingTimeInterval(720)
    var winCache: CGRect = .zero
    var treeCache: (at: Date, root: TreeNode)?
    static var treeFromDump = false
    var smallTargets: [String: String] = [:]
    var tappedTargets: Set<String> = []
    var zeroTexts: Set<String> = []
    static var zeroReported: Set<String> = []

    static let popupIDs: [String] = ["popup-card", "popup-close", "confirm-go", "confirm-cancel", "report-continue", "moment-continue", "store-celebrate-done",
                                     "alarm-choice-0", "celebration-next-goal", "alert-continue", "error-ok", "unlock-go", "alarm-choice-0", "alarm-choice-0"]
    static let closeIDs: [String] = ["popup-close", "confirm-cancel", "report-continue", "moment-continue", "alarm-choice-0", "celebration-next-goal", "alert-continue", "error-ok",
                                     "alarm-choice-0", "alarm-choice-0", "store-celebrate-done"]

    static let backID: String = "back-button"
    static let baseFlags: [String] = ["-showcase", "-showcase-rich", "-showcase-board"] + SeededGame.flags + ["-showcase-trades", "factory",
                                      "-ui-calm", "-ui-signed-in", "-ui-tour-world", "-ui-no-prompts"]

    static let decisionTours: [String] = ["testT50_", "testT01_", "testT21_", "testT21c_", "testT40_", "testT42_"]

    var seedFlags: [String] {
        if name.contains("testT25_") { return ["-ui-tour-build", "-ui-tour-build-funds"] }
        if name.contains("testT26_") { return ["-ui-tour-build-funds"] }
        if name.contains("testT46_") { return ["-ui-tour-build-funds"] }
        if name.contains("testT47_") { return ["-ui-tour-build-funds", "-ui-tour-contract-late"] }
        if name.contains("testT32_") { return ["-ui-tour-grace"] }
        if name.contains("testL07_") { return ["-ui-tour-poor"] }
        if name.contains("testL08_") { return ["-ui-tour-cafe-manager"] }
        for state in ["closed", "bust", "sold", "gone"] where name.contains("testT55_" + state) { return ["-ui-tour-state-" + state] }
        if name.contains("testT49_") || name.contains("testT20d_") { return ["-ui-probe"] }
        if name.contains("testT41_") { return ["-showcase-gold"] }
        if name.contains("testT33_PlayerMarket") { return ["-ui-tour-spare-machine"] }
        if name.contains("testT21c_OneDecisionCard") { return ["-ui-tour-decisions", "-ui-tour-day-events"] }
        return Self.decisionTours.contains { name.contains($0) } ? ["-ui-tour-decisions"] : []
    }

    var launchFlags: [String] { Self.baseFlags + ["-ui-coach-off"] + seedFlags }

    func isBack(_ h: Hit) -> Bool { h.id == Self.backID && h.type == .button }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        testDeadline = Date().addingTimeInterval(720)
        winCache = .zero
        smallTargets = [:]
        tappedTargets = []
        app = XCUIApplication()
        app.launchArguments = launchFlags
        app.launch()
        let end: Date = Date().addingTimeInterval(420)
        var home = false
        while Date() < end && !home {
            if let later = hit("alarm-choice-0") { tapCenter(later); pause(1) } else if popupUp() { closePopup() }
            var closes = 0
            while closes < 10 && popupUp(1) { closePopup(); closes += 1 }
            if !popupUp() { _ = goTab("Home") }
            home = !popupUp() && homeVisible(3)
        }
        if !home {
            if popupUp() { popupDiag("launch"); log.record(.fail, "launch: Home summary visible", "a popup still covers Home after closing up to 10") }
            else { log.record(.fail, "launch: Home summary visible", "no 'Net worth' text 420 s after launch; \(hits().count) elements read, hierarchy text dump \(Self.treeFromDump)") }
        }
    }

    override func tearDown() {
        let tour: String = String(name.split(separator: " ").last?.dropLast() ?? "tour")
        if !tappedTargets.isEmpty {
            let small: [String] = smallTargets.keys.sorted().map { "\($0) \(smallTargets[$0] ?? "")" }
            if small.isEmpty { log.record(.pass, "tap targets \(tour): all \(tappedTargets.count) tapped buttons are 44 pt or more", "") }
            else { log.record(.fail, "tap targets \(tour): \(small.count) of \(tappedTargets.count) tapped buttons under 44 pt", small.prefix(12).joined(separator: "; ")) }
        }
        super.tearDown()
    }

    override class func tearDown() {
        TourLogStore.shared.finish()
        super.tearDown()
    }

    func step(_ name: String, _ body: () -> R) {
        let tour: String = String(self.name.split(separator: " ").last?.dropLast() ?? "tour")
        if Date() > testDeadline || Date().timeIntervalSince(Self.runStart) > 70 * 60 {
            attachSettledScreen("\(tour)-\(name)")
            log.record(.fail, name, "not run: time cap reached (12 min per test / 70 min per shard)")
            return
        }
        let t0: Date = Date()
        let r: R = body()
        let took: String = " [\(Int(Date().timeIntervalSince(t0)))s]"
        attachSettledScreen("\(tour)-\(name)")
        switch r {
        case .pass(let m): log.record(.pass, name, m + took)
        case .fail(let m): log.record(.fail, name, m + took); treeDiag(name); XCTFail("\(name): \(m)")
        case .skip(let m): log.record(.fail, name, "not reachable: " + m + took); treeDiag(name); XCTFail("\(name): not reachable: \(m)")
        case .waiting(let m): log.record(.skip, name, "nothing waiting: " + m + took)
        }
    }

    func attachSettledScreen(_ title: String) {
        var shot: XCUIScreenshot = XCUIScreen.main.screenshot()
        let end: Date = Date().addingTimeInterval(4)
        while Date() < end {
            pause(0.5)
            let next: XCUIScreenshot = XCUIScreen.main.screenshot()
            let unchanged: Bool = next.pngRepresentation == shot.pngRepresentation
            shot = next
            if unchanged { break }
        }
        let attachment: XCTAttachment = XCTAttachment(screenshot: shot)
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func pause(_ s: Double = 0.6) {
        Thread.sleep(forTimeInterval: s)
        treeCache = nil
    }

    func homeVisible(_ t: TimeInterval = 8) -> Bool {
        var n = 0
        while n < 3 && popupUp(n == 0 ? 0.5 : 1) { closePopup(prefer: ["report-continue"]); n += 1 }
        return find(wait: t) { $0.id.hasPrefix("home-company-") || $0.label == "Net worth" || $0.label == "NET WORTH" || $0.id == "next-day" } != nil
    }

    func readTree() -> TreeNode {
        if let cached = treeCache, Date().timeIntervalSince(cached.at) < 0.3 { return cached.root }
        var tree: TreeNode?
        if !Self.treeFromDump, let snapshot = try? app.snapshot() {
            let candidate: TreeNode = TreeNode(snapshot)
            if candidate.looksComplete { tree = candidate } else {
                Self.treeFromDump = true
                log.note("accessibility snapshot returned \(candidate.count) elements; the hierarchy is read from its text dump from here on")
            }
        }
        let read: TreeNode = tree ?? HierarchyDump.parse(app.debugDescription) ?? TreeNode(id: "", label: "", value: "", frame: .zero, type: .application, selected: false, enabled: true)
        treeCache = (Date(), read)
        return read
    }

    func windowRect(_ tree: TreeNode) -> CGRect {
        if let largest = tree.windowFrames().max(by: { (a: CGRect, b: CGRect) -> Bool in a.width * a.height < b.width * b.height }) { return largest }
        let a: CGRect = app.frame
        return a.width >= 200 ? a : CGRect(x: 0, y: 0, width: 402, height: 874)
    }

    func win() -> CGRect {
        if winCache.width < 200 { winCache = windowRect(readTree()) }
        return winCache
    }

    func screenPoint(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        let w: CGRect = win()
        let at: CGVector = CGVector(dx: x.isFinite ? x : w.midX, dy: y.isFinite ? y : w.midY)
        return app.coordinate(withNormalizedOffset: .zero).withOffset(at)
    }

    @discardableResult
    func tapCenter(_ h: Hit) -> Bool {
        let r: CGRect = h.frame.intersection(win())
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return false }
        screenPoint(r.midX, r.midY).tap()
        return true
    }

    @discardableResult
    func hold(_ h: Hit, _ seconds: TimeInterval) -> Bool {
        let r: CGRect = h.frame.intersection(win())
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return false }
        screenPoint(r.midX, r.midY).press(forDuration: seconds)
        pause(0.5)
        return true
    }

    func hits() -> [Hit] {
        let tree: TreeNode = readTree()
        let w: CGRect = windowRect(tree)
        var out: [Hit] = []
        func boxed(_ f: CGRect, _ boxes: [CGRect]) -> CGRect {
            boxes.filter { (b: CGRect) -> Bool in
                f.height <= b.height && f.minX >= b.minX - 1 && f.maxX <= b.maxX + 1
            }.reduce(CGRect.infinite) { (r: CGRect, b: CGRect) -> CGRect in r.isInfinite ? b : r.intersection(b) }
        }
        func visit(_ n: TreeNode, _ inH: Bool, _ inP: Bool, _ inBoxes: [CGRect]) {
            let f: CGRect = n.frame
            var h: Bool = inH
            var p: Bool = inP
            var boxes: [CGRect] = inBoxes
            if n.type == .scrollView || n.type == .collectionView || n.type == .table {
                if n.children.contains(where: { (c: TreeNode) -> Bool in c.frame.maxX > f.maxX + 2 || c.frame.minX < f.minX - 2 }) { h = true }
                if f.height >= 160 { p = true }
                if !f.isNull, !f.isInfinite, f.width >= 1, f.height >= 1 { boxes.append(f) }
            }
            let clip: CGRect = boxed(f, boxes)
            if n.type == .staticText, !n.label.isEmpty, f.isNull || f.width < 1 || f.height < 1 { zeroTexts.insert(String(n.label.prefix(40))) }
            if !f.isNull, !f.isInfinite, f.width >= 1, f.height >= 1, f.maxX > w.minX + 1, f.minX < w.maxX - 1, f.maxY > w.minY, f.minY < w.maxY {
                out.append(Hit(id: n.id, label: n.label, value: n.value, frame: f, type: n.type, selected: n.selected, enabled: n.enabled, hScroll: h, inPane: p, clip: clip))
            }
            for c in n.children { visit(c, h, p, boxes) }
        }
        visit(tree, false, false, [])
        return out
    }

    func band(_ hs: [Hit]) -> (top: CGFloat, bottom: CGFloat) {
        let w: CGRect = win()
        if let card = hs.first(where: { $0.id == "popup-card" }) {
            return (w.minY + 52, min(card.frame.maxY, w.maxY - 24) - 2)
        }
        if hs.contains(where: { $0.id == "day-report" }) { return (w.minY + 52, w.maxY - 24) }
        let bar: CGFloat = hs.filter { ($0.id.hasPrefix("tab-") || $0.id == "next-day") && $0.type == .button && $0.frame.minY > w.midY }.map { $0.frame.minY }.min() ?? (w.maxY - 24)
        let pane: CGFloat = hs.filter { (h: Hit) -> Bool in
            [.scrollView, .collectionView, .table].contains(h.type) && h.frame.width >= w.width * 0.9 && h.frame.height >= w.height * 0.4 && h.frame.minY < w.midY
        }.map { $0.frame.minY }.max() ?? w.minY
        return (max(w.minY + 52, pane), min(bar, w.maxY - 24) - 2)
    }

    func scrollRoom(_ hs: [Hit]) -> (top: CGFloat, bottom: CGFloat)? {
        let w: CGRect = win()
        let b = band(hs)
        let areas: [CGRect] = hs.filter { (h: Hit) -> Bool in [.scrollView, .collectionView, .table].contains(h.type) }
            .map { (h: Hit) -> CGRect in h.frame.intersection(CGRect(x: w.minX, y: b.top, width: w.width, height: b.bottom - b.top)) }
            .filter { (r: CGRect) -> Bool in !r.isNull && r.width >= w.width / 2 && r.height >= 160 }
        guard let top = areas.map(\.minY).max(), let bottom = areas.map(\.maxY).min(), bottom - top >= 100 else { return nil }
        return (top, bottom)
    }

    func find(wait: TimeInterval = 0, _ pred: (Hit) -> Bool) -> Hit? {
        let end: Date = Date().addingTimeInterval(wait)
        repeat {
            let hs: [Hit] = hits()
            let all: [Hit] = hs.filter(pred)
            if !all.isEmpty {
                let b = band(hs)
                let ranked: [Hit] = all.sorted { (a: Hit, c: Hit) -> Bool in
                    let ai: Bool = a.frame.midY >= b.top && a.frame.midY <= b.bottom, ci: Bool = c.frame.midY >= b.top && c.frame.midY <= b.bottom
                    if ai != ci { return ai }
                    let ab: Bool = a.type == .button, cb: Bool = c.type == .button
                    if ab != cb { return ab }
                    return false
                }
                return ranked[0]
            }
            if Date() >= end { break }
            pause(0.4)
        } while true
        return nil
    }

    func has(_ id: String, wait: TimeInterval = 0) -> Bool { find(wait: wait) { $0.id == id } != nil }
    func hit(_ id: String, wait: TimeInterval = 0) -> Hit? { find(wait: wait) { $0.id == id } }
    func isSelected(_ id: String) -> Bool { find { $0.id == id && $0.type == .button }?.selected ?? false }
    func onScreenText(_ s: String) -> Bool { find { $0.label.localizedCaseInsensitiveContains(s) || $0.value.localizedCaseInsensitiveContains(s) } != nil }

    func dragPage(_ dy: CGFloat, x: CGFloat? = nil) {
        let w: CGRect = win()
        let room = scrollRoom(hits())
        let low: CGFloat = w.minY + w.height * 0.68, high: CGFloat = w.minY + w.height * 0.32
        let from: CGFloat = dy < 0 ? min(low, (room?.bottom ?? low + 30) - 30) : max(high, (room?.top ?? high - 30) + 30)
        let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
        let start: XCUICoordinate = o.withOffset(CGVector(dx: x ?? w.midX, dy: from))
        let stop: XCUICoordinate = o.withOffset(CGVector(dx: x ?? w.midX, dy: from + dy))
        start.press(forDuration: 0.05, thenDragTo: stop, withVelocity: .slow, thenHoldForDuration: 0.15)
        pause(0.4)
    }

    func scrollToFind(limit: Int = 12, _ pred: (Hit) -> Bool) -> Hit? {
        let gutter: CGFloat = win().minX + 12
        var drags = 0
        var travelled: CGFloat = 0
        var previous: [Hit] = hits()
        let top: [String] = placeKeys(previous)
        while drags < limit {
            dragPage(-380, x: gutter)
            drags += 1
            if let h = find(pred) { return h }
            let now: [Hit] = hits()
            let moved: CGFloat = scrollShift(previous, now)
            previous = now
            if moved < 8 { break }
            travelled += moved
        }
        var back = 0
        while travelled > 16 && back < limit && !atPlace(top) {
            let d: CGFloat = min(380, travelled - 6)
            dragPage(d, x: gutter)
            travelled -= d
            back += 1
        }
        return nil
    }

    func answerInPane(_ pred: (Hit) -> Bool, wait: TimeInterval = 3) -> Hit? {
        _ = find(wait: wait) { (h: Hit) -> Bool in h.id.hasPrefix("chat-answer-") || h.id.hasPrefix("talk-") }
        _ = settled { (h: Hit) -> Bool in h.id.hasPrefix("chat-answer-") || h.id.hasPrefix("talk-") }
        for _ in 0..<8 {
            let hs: [Hit] = hits()
            let bottom: CGFloat = band(hs).bottom
            let top: CGFloat = win().minY + 52
            func open(_ x: Hit) -> Bool { pred(x) && x.shown.height >= min(44, x.frame.height) && x.shown.midY <= bottom - 8 && x.shown.minY >= top }
            if hs.contains(where: open), let h = settled(pred), open(h) { return h }
            guard let target = hs.first(where: pred), !target.clip.isInfinite, !target.clip.isNull else { pause(0.5); continue }
            let box: CGRect = target.clip
            let below: CGFloat = target.frame.maxY - min(box.maxY, bottom)
            let above: CGFloat = box.minY - target.frame.minY
            guard below > 1 || above > 1 else { pause(0.5); continue }
            let reach: CGFloat = min(140, box.height - 32, (below > 1 ? below : above) + 24)
            guard reach >= 30 else { pause(0.5); continue }
            let start: CGFloat = below > 1 ? min(box.maxY, bottom) - 16 : box.minY + 16
            let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
            let from: XCUICoordinate = o.withOffset(CGVector(dx: box.midX, dy: start))
            let to: XCUICoordinate = o.withOffset(CGVector(dx: box.midX, dy: below > 1 ? start - reach : start + reach))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.15)
            pause(0.4)
        }
        return find(pred).flatMap { (h: Hit) -> Hit? in h.shown.isNull || h.shown.height < 1 ? nil : h }
    }

    func bringIn(_ pred: (Hit) -> Bool, wait: TimeInterval = 3, search: Bool = false) -> Hit? {
        var found: Hit? = find(wait: wait, pred)
        if found == nil && search { found = scrollToFind(pred) }
        guard var h = found else { return nil }
        if h.id == "next-day" || h.id.hasPrefix("tab-") { return h }
        var tries = 0
        while tries < 8 {
            if let dy = innerScroll(h) {
                dragInside(h.clip, dy)
                guard let again = find(wait: 1, pred) else { return nil }
                let stuck: Bool = abs(again.frame.minY - h.frame.minY) < 2
                h = again
                tries += 1
                if stuck { return h.shown.isNull || h.shown.height < 1 ? nil : h }
                continue
            }
            let b = band(hits())
            let cut: CGFloat = h.clip.isInfinite || h.clip.isNull ? 0 : max(0, h.frame.maxY - h.clip.maxY)
            if cut > 2 && h.frame.height < h.clip.height && !(h.shown.height >= min(44, h.frame.height) && h.shown.minY < b.bottom) {
                dragPage(-min(300, cut + 40), x: max(win().minX + 30, min(win().maxX - 30, h.frame.midX)))
                guard let again = find(wait: 1, pred) else { return nil }
                let stuck: Bool = abs(again.frame.minY - h.frame.minY) < 2
                h = again
                tries += 1
                if stuck { return h }
                continue
            }
            if h.frame.midY >= b.top && h.frame.midY <= b.bottom { return h }
            if !h.inPane && h.frame.minY >= win().minY + 44 && h.frame.midY < b.top { return h }
            if h.inPane && !h.id.isEmpty && h.frame.minY >= win().minY + 44 && h.frame.midY < b.top && app.descendants(matching: h.type).matching(identifier: h.id).firstMatch.isHittable { return h }
            if h.frame.midY > b.bottom && h.frame.maxY <= win().maxY && tabBarCovered() { return h }
            let dy: CGFloat = h.frame.midY > b.bottom ? -min(300, h.frame.midY - b.bottom + 80) : min(300, b.top - h.frame.midY + 80)
            dragPage(dy, x: max(win().minX + 30, min(win().maxX - 30, h.frame.midX)))
            guard let again = find(wait: 1, pred) else { return nil }
            h = again
            tries += 1
        }
        return nil
    }

    func innerScroll(_ h: Hit) -> CGFloat? {
        let w: CGRect = win()
        guard !h.clip.isInfinite, !h.clip.isNull, h.clip.height < w.height * 0.5, h.frame.height <= h.clip.height else { return nil }
        let seen: CGFloat = h.shown.isNull ? 0 : h.shown.height
        guard seen < min(44, h.frame.height * 0.5) else { return nil }
        let reach: CGFloat = h.clip.height * 0.8
        if h.frame.maxY > h.clip.maxY { return -min(reach, max(60, h.frame.maxY - h.clip.maxY + 12)) }
        return min(reach, max(60, h.clip.minY - h.frame.minY + 12))
    }

    func dragInside(_ area: CGRect, _ dy: CGFloat) {
        let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
        let from: CGFloat = dy < 0 ? area.maxY - 8 : area.minY + 8
        let start: XCUICoordinate = o.withOffset(CGVector(dx: area.minX + 12, dy: from))
        let stop: XCUICoordinate = o.withOffset(CGVector(dx: area.minX + 12, dy: from + dy))
        start.press(forDuration: 0.05, thenDragTo: stop, withVelocity: .slow, thenHoldForDuration: 0.15)
        pause(0.4)
    }

    func settled(_ pred: (Hit) -> Bool) -> Hit? {
        guard var h = find(pred) else { return nil }
        for _ in 0..<4 {
            pause(0.35)
            guard let again = find(pred) else { return nil }
            if abs(again.frame.minY - h.frame.minY) < 1 && abs(again.frame.minX - h.frame.minX) < 1 { return again }
            h = again
        }
        return h
    }

    func pageBackUp(until shown: (Hit) -> Bool) {
        let w: CGRect = win()
        for _ in 0..<8 {
            if let h = find(shown), h.frame.minY >= band(hits()).top - 60 { return }
            dragPage(380, x: w.minX + 12)
        }
    }

    func tabBarCovered() -> Bool {
        let tab: XCUIElement = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tab-'")).firstMatch
        return tab.exists && !tab.isHittable
    }

    @discardableResult
    func touch(_ h: Hit) -> Bool {
        let whole: CGRect = h.frame.intersection(win())
        let seen: CGRect = h.shown.intersection(win())
        let r: CGRect = !whole.isNull && !seen.isNull && seen.contains(CGPoint(x: whole.midX, y: whole.midY)) ? whole : seen
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return false }
        if h.type == .button || h.type == .cell {
            let key: String = h.name
            tappedTargets.insert(key)
            if h.frame.width < 43.5 || h.frame.height < 43.5 { smallTargets[key] = "\(Int(h.frame.width))x\(Int(h.frame.height))" }
        }
        screenPoint(r.midX, r.midY).tap()
        pause(0.7)
        return true
    }

    @discardableResult
    func tapWhere(wait: TimeInterval = 3, search: Bool = false, _ pred: (Hit) -> Bool) -> Bool {
        guard bringIn(pred, wait: wait, search: search) != nil else { return false }
        guard let now = settled(pred) else { return false }
        if noteBefore { lastBefore = signature() }
        return touch(now)
    }

    @discardableResult func tapID(_ id: String, wait: TimeInterval = 3, search: Bool = false) -> Bool {
        openManageFor(id)
        return tapWhere(wait: wait, search: search) { $0.id == id }
    }

    func openManageFor(_ id: String) {
        let opener: String
        switch id {
        case "company-tab-team", "company-tab-sales": opener = "company-tab-manage"
        default: return
        }
        guard find(wait: 0.5, { (h: Hit) -> Bool in h.id == id }) == nil else { return }
        _ = tapWhere(wait: 3, search: true) { $0.id == opener }
    }
    func tapThroughBuildSteps() -> Bool {
        tapID("build-kind-house", wait: 6, search: true) && tapID("build-next", search: true) && tapID("build-next", wait: 6, search: true)
            && tapID("build-runner-you", wait: 6, search: true)
    }

    @discardableResult func tapText(_ text: String, wait: TimeInterval = 3) -> Bool {
        tapWhere(wait: wait) { ($0.type == .button || $0.type == .cell) && $0.label.localizedCaseInsensitiveContains(text) }
    }
    @discardableResult func tapLabel(_ prefix: String, wait: TimeInterval = 3) -> Bool {
        tapWhere(wait: wait) { ($0.type == .button || $0.type == .cell) && $0.label.hasPrefix(prefix) }
    }
    @discardableResult func tapEnabled(_ id: String, wait: TimeInterval = 3) -> Bool { tapWhere(wait: wait) { $0.id == id && $0.type == .button && $0.enabled } }
    @discardableResult func tapPrefix(_ p: String, wait: TimeInterval = 3) -> Bool { tapWhere(wait: wait) { $0.id.hasPrefix(p) && $0.type == .button } }

    func ids(prefix: String, wait: TimeInterval = 3) -> [String] {
        _ = find(wait: wait) { $0.id.hasPrefix(prefix) }
        var out: [String] = []
        for h in hits() where h.id.hasPrefix(prefix) && h.type == .button && !out.contains(h.id) { out.append(h.id) }
        return out
    }

    func primaryInView(_ id: String, wait: TimeInterval = 3) -> R {
        guard let h = find(wait: wait, { $0.id == id || $0.id == id + "-blocked" }) else { return .fail("no \(id) on the screen") }
        let b = band(hits())
        if h.frame.minY < b.top - 8 || h.frame.maxY > b.bottom + 2 { return .fail("\(id) is off the visible area without scrolling (y \(Int(h.frame.minY))-\(Int(h.frame.maxY)), band \(Int(b.top))-\(Int(b.bottom)))") }
        return .pass(h.id.hasSuffix("-blocked") ? "shown, blocked with its reason" : "")
    }

    func engageAgency() -> Bool {
        if has("hire-talk-terms", wait: 2) { return true }
        guard tapWhere(wait: 3, { $0.type == .button && $0.id.hasPrefix("hire-role-") }) else { return false }
        guard tapID("hire-find-role", wait: 3) else { return false }
        if has("hire-talk-terms", wait: 2) { return true }
        guard tapWhere(wait: 3, search: true, { $0.type == .button && $0.id == "hire-engage-agency" }) else { return false }
        if has("confirm-go", wait: 3) { closePopup(prefer: ["confirm-go"]) }
        return has("hire-talk-terms", wait: 6)
    }

    func keyboardGone(_ wait: TimeInterval) -> Bool {
        let end: Date = Date().addingTimeInterval(wait)
        repeat {
            if app.keyboards.count == 0 { return true }
            pause(0.2)
        } while Date() < end
        return app.keyboards.count == 0
    }

    func probe() -> String { hits().first(where: { $0.id == "event-probe" })?.label ?? "no event probe on screen" }

    func popupUp(_ wait: TimeInterval = 0) -> Bool { find(wait: wait) { Self.popupIDs.contains($0.id) } != nil }

    var diagCount = 0
    func titleDiag(_ why: String) {
        let hs: [Hit] = hits()
        let w: CGRect = win()
        let card: CGRect? = hs.first(where: { $0.id == "popup-card" })?.frame
        let top: CGFloat = card.map { $0.minY } ?? w.minY + 50
        let bottom: CGFloat = card.map { $0.minY + 90 } ?? w.minY + 190
        var lines: [String] = ["title diag (\(why)): card \(card.map { rectText($0) } ?? "none"), head band \(top)-\(bottom)"]
        for h in hs where h.frame.maxY >= top - 20 && h.frame.minY <= bottom + 40 {
            let type: String = HierarchyDump.types.first { $0.value == h.type }?.key ?? String(h.type.rawValue)
            lines.append("head: \(type) '\(h.id)' '\(String(h.label.prefix(40)))' \(rectText(h.frame)) top \(h.frame.minY)")
        }
        for l in lines.prefix(40) { log.note(l) }
        let dump: XCTAttachment = XCTAttachment(string: app.debugDescription)
        dump.name = "title-" + String(why.prefix(60))
        dump.lifetime = .keepAlways
        add(dump)
    }

    func treeDiag(_ why: String) {
        let tree: TreeNode = readTree()
        let w: CGRect = windowRect(tree)
        var lines: [String] = ["tree diag (\(why)): window \(rectText(w)), \(tree.count) nodes"]
        func extent(_ n: TreeNode) -> CGRect {
            n.children.reduce(CGRect.null) { (r: CGRect, c: TreeNode) -> CGRect in
                let own: CGRect = c.frame.width >= 1 && c.frame.height >= 1 ? c.frame : .null
                return r.union(own).union(extent(c))
            }
        }
        func scrolls(_ n: TreeNode) {
            if n.type == .scrollView || n.type == .collectionView || n.type == .table {
                let e: CGRect = extent(n)
                lines.append("scroll '\(n.id)' frame \(rectText(n.frame)) content \(e.isNull ? "none" : rectText(e)) over-bottom \(e.isNull ? 0 : Int(e.maxY - n.frame.maxY))")
            }
            for c in n.children { scrolls(c) }
        }
        scrolls(tree)
        let hs: [Hit] = hits()
        let barTop: CGFloat = hs.filter { $0.id.hasPrefix("tab-") && $0.type == .button }.map { $0.frame.minY }.max() ?? w.maxY
        lines.append("tab bar top \(Int(barTop))")
        let content: [Hit] = hs.filter { !$0.id.hasPrefix("tab-") && !$0.label.isEmpty }.sorted { $0.frame.maxY > $1.frame.maxY }
        for h in content.prefix(6) { lines.append("low: \(HierarchyDump.types.first { $0.value == h.type }?.key ?? String(h.type.rawValue)) '\(h.id)' '\(String(h.label.prefix(40)))' \(rectText(h.frame))") }
        let ids: [String] = hs.filter { !$0.id.isEmpty && !$0.id.hasPrefix("tab-") }.map { "\($0.id)@\(Int($0.frame.minY))" }
        lines.append("ids: " + ids.prefix(60).joined(separator: " "))
        let texts: [String] = hs.filter { $0.type == .staticText && !$0.label.isEmpty }.map { "'\(String($0.label.prefix(50)))'@\(Int($0.frame.minY))" }
        lines.append("texts: " + texts.prefix(60).joined(separator: " "))
        for l in lines { log.note(l) }
        let dump: XCTAttachment = XCTAttachment(string: app.debugDescription)
        dump.name = "tree-" + String(why.prefix(60))
        dump.lifetime = .keepAlways
        add(dump)
    }

    func rectText(_ r: CGRect) -> String { "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))" }

    func popupDiag(_ why: String) {
        guard diagCount < 8 else { return }
        diagCount += 1
        let hs: [Hit] = hits()
        let found: [String] = Self.popupIDs.compactMap { (id: String) -> String? in
            guard let h = hs.first(where: { $0.id == id }) else { return nil }
            return "\(id)@\(Int(h.frame.minX)),\(Int(h.frame.minY)),\(Int(h.frame.width))x\(Int(h.frame.height))"
        }
        log.note("popup diag (\(why)): " + found.joined(separator: " "))
    }

    func waitPopupGone(_ t: TimeInterval = 3) -> Bool {
        let end: Date = Date().addingTimeInterval(t)
        while Date() < end {
            if !popupUp() { return true }
            pause(0.25)
        }
        return !popupUp()
    }

    func closePopup(prefer: [String] = []) {
        let ids: [String] = prefer + Self.closeIDs
        func tapFirst() -> Bool {
            let hs: [Hit] = hits()
            for id in ids {
                guard let h = hs.first(where: { $0.id == id && $0.type == .button }) else { continue }
                if id == "confirm-go" { hold(h, 1.5) } else { tapCenter(h) }
                return true
            }
            return false
        }
        if tapFirst() { pause(0.6); return }
        if let close = hits().first(where: { $0.type == .button && $0.label == "Close" }), tapCenter(close) { pause(0.6); return }
        for _ in 0..<3 {
            let from: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let to: XCUICoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            from.press(forDuration: 0.1, thenDragTo: to)
            pause(0.3)
            if tapFirst() { pause(0.6); return }
        }
        let labels: [String] = ["Continue", "OK", "Done", "Close", "Got it", "Not now", "Later", "Cancel", "Dismiss", "Skip", "No thanks", "Keep", "Next"]
        let hs: [Hit] = hits()
        for l in labels {
            if let b = hs.first(where: { $0.type == .button && $0.label.caseInsensitiveCompare(l) == .orderedSame }), tapCenter(b) { pause(0.6); return }
        }
        let names: String = hs.filter { $0.type == .button }.prefix(12).map { "\($0.id)|\($0.label)" }.joined(separator: ", ")
        popupDiag("no close button tappable after scrolling; buttons: " + names)
        if let bd = hs.first(where: { $0.id == "popup-backdrop" }) { screenPoint(bd.frame.midX, bd.frame.minY + bd.frame.height * 0.02).tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).tap() }
        pause(0.6)
    }

    func tapBack() -> Bool {
        guard let h = find({ isBack($0) }) else { return false }
        touch(h)
        pause(0.3)
        return true
    }

    func toRoot() {
        for _ in 0..<8 {
            if popupUp() { closePopup(); continue }
            if !tapBack() { break }
        }
    }

    func tabState() -> String {
        let hs: [Hit] = hits()
        let tabs: String = hs.filter { $0.id.hasPrefix("tab-") && $0.type == .button }.map { "\($0.id)\($0.selected ? "*" : "")" }.joined(separator: " ")
        let others: [String] = hs.filter { $0.type == .button && !$0.id.hasPrefix("tab-") }.prefix(30).map { $0.name }
        return "tabs: \(tabs); buttons: \(others.joined(separator: ","))"
    }

    func tabIDs() -> [String] { ids(prefix: "tab-") }

    func tabBarUp(_ wait: TimeInterval = 0) -> Bool {
        find(wait: wait, { $0.id.hasPrefix("tab-") && $0.type == .button }) != nil
    }

    func backToTabs() {
        var n = 0
        while n < 8 {
            if popupUp() { closePopup(); n += 1; continue }
            guard tapBack() else { break }
            pause(0.4)
            n += 1
        }
    }

    @discardableResult
    func goTab(_ title: String) -> Bool {
        var n = 0
        while popupUp() && n < 4 { closePopup(); n += 1 }
        backToTabs()
        if title == "Home", find(wait: 1, { $0.id == "tab-Home" && $0.type == .button }) == nil, has("next-day", wait: 3) { return true }
        guard let t = find(wait: 4, { $0.id == "tab-\(title)" && $0.type == .button }) else { return false }
        touch(t)
        pause(0.5)
        if !(find({ $0.id == "tab-\(title)" && $0.type == .button })?.selected ?? false), let again = find({ $0.id == "tab-\(title)" && $0.type == .button }) { touch(again); pause(0.5) }
        return true
    }

    @discardableResult
    func goGroup(_ home: String) -> Bool {
        guard goTab("Group") else { return false }
        if home == "Overview" { return find(wait: 3, { $0.id == "group-add" }) != nil }
        return tapID("group-home-tab-\(home)", wait: 3, search: true)
    }

    func gridUp(_ t: TimeInterval = 0) -> Bool { find(wait: t) { $0.id.hasPrefix("phone-app-") && $0.type == .button } != nil }

    var lastOpenWhy: String = ""

    @discardableResult
    func openPhoneApp(_ name: String) -> Bool {
        lastOpenWhy = ""
        guard goTab("Phone") else { lastOpenWhy = "no Phone tab"; return false }
        guard gridUp(6) else { lastOpenWhy = "grid not shown"; log.note("phone grid not shown: " + tabState()); return false }
        let pred: (Hit) -> Bool = { $0.id == "phone-app-\(name)" && $0.type == .button }
        guard let tile = bringIn(pred, wait: 1.5) else {
            if openViaTab(name) { lastOpenWhy = "pick"; return true }
            lastOpenWhy = "hidden"
            log.note("no tile \(name) on the grid and it is not a tab: tiles=" + ids(prefix: "phone-app-", wait: 0).map { String($0.dropFirst(10)) }.joined(separator: ","))
            return false
        }
        if !tile.enabled { lastOpenWhy = "hidden"; return false }
        touch(tile)
        pause(0.8)
        return true
    }

    func openViaTab(_ name: String) -> Bool {
        var n = 0
        while popupUp() && n < 3 { closePopup(); n += 1 }
        backToTabs()
        if let t = find({ $0.id == "tab-\(name)" && $0.type == .button }) {
            touch(t); pause(0.5)
            if !(find({ $0.id == "tab-\(name)" && $0.type == .button })?.selected ?? false), let a = find({ $0.id == "tab-\(name)" && $0.type == .button }) { touch(a) }
            return true
        }
        return false
    }

    static var companyMisses = 0

    static let companyRank: [String: Int] = ["Caf": 0, "Gym": 1, "Fact": -1]

    func companyRows() -> [Hit] {
        var seen: Set<String> = []
        let rows: [Hit] = hits().filter { (h: Hit) -> Bool in
            guard h.id.hasPrefix("home-company-"), Int(h.id.dropFirst(13)) != nil else { return false }
            return seen.insert(h.id).inserted
        }
        return rows.sorted { (a: Hit, b: Hit) -> Bool in
            (Int(a.id.dropFirst(13)) ?? Int.max) < (Int(b.id.dropFirst(13)) ?? Int.max)
        }
    }

    func factorySalesShows() -> Bool {
        guard tapID("company-tab-sales", wait: 3) else { return false }
        return bringIn({ (h: Hit) -> Bool in h.id == "sales-part-customers" }, wait: 4, search: true) != nil
    }

    @discardableResult
    func openCompany(_ part: String, probe: (() -> Bool)? = nil) -> Bool {
        if Self.companyMisses >= 3 { return false }
        guard goTab("Home") else { return false }
        _ = bringIn({ (h: Hit) -> Bool in h.id.hasPrefix("home-company-") }, wait: 6, search: true)
        var order: [String] = companyRows().map { (h: Hit) -> String in h.id }
        if let rank = Self.companyRank[part], !order.isEmpty {
            let want: String = rank < 0 ? order[order.count - 1] : order[min(rank, order.count - 1)]
            order = [want] + order.filter { (id: String) -> Bool in id != want }
        }
        let check: () -> Bool = { () -> Bool in
            if let probe { return probe() }
            return part == "Fact" ? self.factorySalesShows() : true
        }
        for id in order {
            guard tapWhere(wait: 1.5, search: true, { (h: Hit) -> Bool in h.id == id }) else { continue }
            if find(wait: 5, { (h: Hit) -> Bool in h.id == "company-tab-dashboard" }) != nil, check() { return true }
            _ = tapBack()
            _ = goTab("Home")
        }
        Self.companyMisses += 1
        log.note("no company row \(part): rows \(order)")
        return false
    }

    func swipeBackFromEdge() {
        let w: CGRect = win()
        let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
        let start: XCUICoordinate = o.withOffset(CGVector(dx: w.minX + 3, dy: w.midY))
        let end: XCUICoordinate = o.withOffset(CGVector(dx: w.minX + w.width * 0.85, dy: w.midY))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0)
        pause(1)
    }

    static let clockText: NSRegularExpression? = try? NSRegularExpression(pattern: "^[0-9]{1,2}[:.][0-9]{2}( ?[AaPp]\\.?[Mm]\\.?)?$")

    func signature() -> TourSig {
        let hs: [Hit] = hits()
        let w: CGRect = win()
        var heads: Set<String> = []
        var back = false
        var tabs: [String] = []
        let card: CGRect? = hs.first(where: { $0.id == "popup-card" })?.frame
        let headTop: CGFloat = card.map { $0.minY } ?? w.minY + 50
        let headBottom: CGFloat = card.map { $0.minY + 90 } ?? w.minY + 190
        for s in hs {
            if isBack(s) { back = true }
            if (s.id.hasPrefix("tab-") || s.id.hasPrefix("company-tab-") || s.id.hasPrefix("group-tab-")) && s.type == .button && s.selected { tabs.append(s.id) }
            if s.id.hasPrefix("tab-") { continue }
            if (s.type == .staticText || s.type == .other), !s.label.isEmpty, s.frame.minY >= headTop - 4, s.frame.maxY < headBottom, s.frame.height < 90 {
                let t: String = s.label.components(separatedBy: ", ")[0]
                let ns: NSString = t as NSString
                if let c = Self.clockText, c.firstMatch(in: t, options: [], range: NSRange(location: 0, length: ns.length)) != nil { continue }
                heads.insert(t)
            }
        }
        return TourSig(heads: heads.sorted(), back: back, tabs: Array(Set(tabs)).sorted())
    }

    func allTexts() -> [(text: String, id: String)] {
        var out: [(text: String, id: String)] = []
        for h in hits() {
            if !h.label.isEmpty { out.append((h.label, h.id)) }
            if !h.value.isEmpty, h.value != h.label { out.append((h.value, h.id)) }
        }
        return out
    }

    func waitingNumber() -> Int? {
        for t in allTexts() {
            if let r = t.text.range(of: "Needs you [0-9]+", options: .regularExpression) {
                return Int(t.text[r].split(separator: " ")[2])
            }
        }
        return nil
    }

    static let rawPatterns: [(name: String, regex: NSRegularExpression)] = {
        let defs: [(String, String)] = [
            ("NaN", "\\bNaN\\b"), ("inf", "(?i)(?<![A-Za-z])-?inf(inity)?(?![A-Za-z])"), ("nil", "\\bnil\\b"), ("null", "\\bnull\\b"),
            ("Optional(", "Optional\\("), ("undefined", "\\bundefined\\b"), ("format token", "%@|%ld|%lld|%d\\b|%s\\b|%\\.[0-9]f"),
            ("template braces", "\\{\\{|\\}\\}|\\$\\{"), ("debug text", "(?i)\\b(debug|lorem ipsum|TODO|FIXME)\\b"), ("infinity sign", "\u{221E}")
        ]
        return defs.compactMap { (d: (String, String)) -> (name: String, regex: NSRegularExpression)? in
            guard let r = try? NSRegularExpression(pattern: d.1) else { return nil }
            return (d.0, r)
        }
    }()

    static let zeroMoney: NSRegularExpression? = try? NSRegularExpression(pattern: "^[\u{00A3}$\u{20AC}]\\s?0([.,]0+)?$")

    func rawProblems(_ screen: String) -> [String] {
        var problems: [String] = []
        var zeros: [String] = []
        for t in allTexts() {
            let ns: NSString = t.text as NSString
            let range: NSRange = NSRange(location: 0, length: ns.length)
            if t.text.hasPrefix("Debug plan") { continue }
            for p in Self.rawPatterns where p.regex.firstMatch(in: t.text, options: [], range: range) != nil {
                let item: String = "\(p.name) in '\(String(t.text.prefix(40)))'"
                if !problems.contains(item) { problems.append(item) }
            }
            if let z = Self.zeroMoney, z.firstMatch(in: t.text, options: [], range: range) != nil { zeros.append(t.text) }
        }
        if !zeros.isEmpty { log.note("\(screen): \(zeros.count) bare zero-money label(s) \(Array(Set(zeros)).prefix(3)) (check they are real zeros)") }
        return problems
    }

    func hasTitle(_ wait: TimeInterval = 2) -> Bool {
        let end: Date = Date().addingTimeInterval(wait)
        repeat {
            if signature().heads.contains(where: { (h: String) -> Bool in !h.trimmingCharacters(in: .whitespaces).isEmpty }) { return true }
            pause(0.3)
        } while Date() < end
        return false
    }

    func sideClips(_ hs: [Hit]) -> [String] {
        let w: CGRect = win()
        var out: [String] = []
        for h in hs where !h.hScroll && !h.label.isEmpty && (h.type == .staticText || h.type == .button) && h.frame.width < w.width + 2 {
            if h.frame.minX < w.minX - 1 || h.frame.maxX > w.maxX + 1 {
                let item: String = "'\(h.label.prefix(24))' x \(Int(h.frame.minX))-\(Int(h.frame.maxX))"
                if !out.contains(item) { out.append(item) }
            }
        }
        return out
    }

    func clipProblem() -> String? {
        let w: CGRect = win()
        var last = ""
        var swipes = 0
        var verdict: String? = nil
        var sides: [String] = []
        let top: [String] = placeKeys(hits())
        let gutter: CGFloat = w.minX + 12
        var travelled: CGFloat = 0
        var previous: [Hit] = []
        for _ in 0..<8 {
            if sideClips(hits()).isEmpty { break }
            pause(0.25)
        }
        while swipes < 7 {
            let hs: [Hit] = hits()
            if popupUp() { break }
            if !previous.isEmpty { travelled += scrollShift(previous, hs) }
            previous = hs
            for c in sideClips(hs) where !sides.contains(c) { sides.append(c) }
            let barTop: CGFloat = hs.filter { $0.id.hasPrefix("tab-") && $0.type == .button }.map { $0.frame.minY }.max() ?? w.maxY
            var lowestMax: CGFloat = 0
            var lowestLabel = ""
            var hidden: [String] = []
            let tabFrames: [CGRect] = hs.filter { ($0.id.hasPrefix("tab-") || $0.id == "next-day") && $0.type == .button }.map { $0.frame.insetBy(dx: -4, dy: -14) }
            for h in hs where !h.id.hasPrefix("tab-") && h.id != "next-day" && h.id != "back-button" && !tabFrames.contains(where: { $0.intersects(h.frame) }) {
                guard h.type == .staticText || h.type == .button || h.type == .textField || h.type == .switch || h.type == .slider else { continue }
                let r: CGRect = h.frame
                guard !h.label.isEmpty, r.minY >= w.minY, r.minY < w.maxY - 1 else { continue }
                if r.minY >= barTop - 1 { hidden.append(String(h.label.prefix(30))); continue }
                if r.maxY > lowestMax { lowestMax = r.maxY; lowestLabel = h.label }
            }
            let key: String = "\(lowestLabel)@\(Int(lowestMax))#\(hidden.joined(separator: "|"))"
            if key == last {
                if !hidden.isEmpty {
                    verdict = "\(hidden.count) element(s) end under the tab bar, e.g. '\(hidden[0])'"
                    treeDiag("under the tab bar after \(swipes) drag(s), travelled \(Int(travelled)) pt")
                }
                else if lowestMax > barTop + 2 { verdict = "'\(String(lowestLabel.prefix(30)))' is cut by \(Int(lowestMax - barTop)) pt at the bottom" }
                swipes -= 1
                break
            }
            last = key
            dragPage(-420, x: gutter)
            swipes += 1
        }
        var back = 0
        while travelled > 16 && back < 9 && !atPlace(top) {
            let d: CGFloat = min(400, travelled - 6)
            dragPage(d, x: gutter)
            travelled -= d
            back += 1
        }
        if !sides.isEmpty { verdict = (verdict.map { $0 + "; " } ?? "") + "cut at the side: " + sides.prefix(3).joined(separator: ", ") }
        return verdict
    }

    func scrollShift(_ before: [Hit], _ after: [Hit]) -> CGFloat {
        var old: [String: CGFloat] = [:]
        for h in before where !h.label.isEmpty && !h.id.hasPrefix("tab-") { old["\(h.id)|\(h.label)"] = h.frame.minY }
        let deltas: [CGFloat] = after.compactMap { (h: Hit) -> CGFloat? in old["\(h.id)|\(h.label)"].map { $0 - h.frame.minY } }
            .filter { abs($0) > 0.5 }
            .sorted()
        return deltas.count < 3 ? 0 : max(0, deltas[deltas.count / 2])
    }

    func placeKeys(_ hs: [Hit]) -> [String] {
        let b = band(hs)
        return hs.filter { (h: Hit) -> Bool in !h.label.isEmpty && !h.id.hasPrefix("tab-") && h.frame.minY >= b.top && h.frame.maxY <= b.bottom }
            .map { (h: Hit) -> String in "\(h.id)|\(h.label.prefix(24))|\(Int(h.frame.minY.rounded()))" }
    }

    func atPlace(_ keys: [String]) -> Bool {
        guard !keys.isEmpty else { return true }
        let now: Set<String> = Set(placeKeys(hits()))
        let kept: Int = keys.filter { now.contains($0) }.count
        return Double(kept) >= Double(keys.count) * 0.7
    }

    func health(_ screen: String, title: Bool = true, clip: Bool = true) -> R {
        var problems: [String] = rawProblems(screen)
        if title && !hasTitle() { problems.append("empty header title"); titleDiag(screen) }
        if clip, let c = clipProblem() { problems.append(c) }
        let fresh: [String] = zeroTexts.subtracting(Self.zeroReported).sorted()
        if !fresh.isEmpty {
            Self.zeroReported.formUnion(fresh)
            log.note("\(screen): \(fresh.count) text(s) with a zero-size frame (invisible): \(fresh.prefix(5))")
        }
        return problems.isEmpty ? .pass() : .fail(problems.prefix(4).joined(separator: "; "))
    }

    func roundTrip(_ name: String, closeWith: [String] = [], leavesScreen: Bool = false, strictText: Bool = true,
                   prepare: () -> Bool = { true }, open: () -> Bool) {
        step(name) {
            toastCleanup()
            guard prepare() else { return .skip("screen not reachable in this game") }
            lastBefore = nil
            let before0: TourSig = signature()
            noteBefore = true
            let opened: Bool = open()
            noteBefore = false
            guard opened else { return .skip("popup trigger not reachable in this game") }
            let before: TourSig = lastBefore ?? before0
            guard popupUp(3) else { return .fail("the tap worked but no popup came up (screen: \(signature().text))") }
            var problems: [String] = rawProblems(name)
            closePopup(prefer: closeWith)
            guard waitPopupGone(3) else { return .fail("the popup did not close with its button") }
            var extra = 0
            while extra < 2, popupUp(1) { problems.append(contentsOf: rawProblems(name + " (notice)")); closePopup(); extra += 1 }
            if popupUp(1) { return .fail("a popup is still up after closing it \(extra + 1) times") }
            pause(0.5)
            let after: TourSig = signature()
            if leavesScreen {
                if before.back && !after.back { return .fail("closing the popup popped the screen to a root: \(before.text) -> \(after.text)") }
            } else if !before.same(after, strictText: strictText) {
                return .fail("closing the popup changed the screen: \(before.text) -> \(after.text)")
            }
            if !problems.isEmpty { return .fail("popup text: " + problems.prefix(3).joined(separator: "; ")) }
            return .pass(leavesScreen ? "now \(after.text)" : "")
        }
    }

    func toastCleanup() {
        var n = 0
        while popupUp() && n < 3 { closePopup(); n += 1 }
    }

    func driveUntilPopup(_ steps: [String]) -> Bool {
        for s in steps {
            if popupUp() { return true }
            let pre: Bool = s.hasPrefix("prefix:")
            let key: String = pre ? String(s.dropFirst(7)) : s
            let pred: (Hit) -> Bool = { pre ? ($0.id.hasPrefix(key) && $0.type == .button) : $0.id == key }
            if bringIn(pred, wait: 2) != nil { lastBefore = signature(); if let now = find(pred) { touch(now) }; pause(0.3) }
        }
        return popupUp(2)
    }
}
