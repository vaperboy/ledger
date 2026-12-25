import SwiftUI
import CoreGraphics
import ImageIO
import Employees

enum FaceSheet {
    private static let lock = NSLock()
    private static var sheets: [FaceSheetID: CGImage] = [:]
    private static var missing: Set<FaceSheetID> = []
    private static var existing: [FaceSheetID: Bool] = [:]
    private static var release: DispatchWorkItem?

    private static func fileName(_ sheet: FaceSheetID) -> String {
        switch sheet {
        case .casual: return "faces-sheet"
        case .suits: return "faces-suits"
        case .workers: return "workers-sheet"
        case .managers: return "managers-sheet"
        }
    }

    private static let workerRowBands: [(Int, Int)] = [(184, 409), (414, 622), (628, 836), (842, 1049), (1054, 1260), (1266, 1469), (1475, 1678), (1684, 1887), (1892, 2095), (2101, 2303), (2309, 2512)]
    private static let workerCols10: [(Int, Int)] = [(68, 224), (230, 383), (389, 543), (549, 703), (706, 863), (868, 1024), (1029, 1182), (1188, 1344), (1349, 1503), (1509, 1667)]
    private static let workerCols8: [(Int, Int)] = [(68, 261), (267, 462), (468, 663), (668, 863), (869, 1064), (1070, 1265), (1270, 1466), (1471, 1667)]
    private static let managerRowBands: [(Int, Int)] = [(154, 371), (379, 603), (610, 834), (841, 1051), (1057, 1261), (1267, 1468), (1474, 1673), (1679, 1878), (1884, 2083), (2090, 2288), (2295, 2492)]
    private static let managerCols: [(Int, Int)] = [(62, 214), (224, 373), (383, 532), (542, 691), (701, 850), (860, 1009), (1019, 1168), (1178, 1327), (1337, 1486), (1496, 1648)]

    private static let suitCols: [(Int, Int)] = [(2, 151), (158, 305), (313, 460), (467, 618), (625, 778), (785, 939), (946, 1099), (1107, 1260), (1268, 1420), (1428, 1578), (1586, 1735), (1742, 1889), (1896, 2045)]
    private static let suitRows: [(Int, Int)] = [(2, 150), (158, 307), (314, 464), (472, 622), (629, 780), (788, 941), (948, 1100), (1108, 1259), (1267, 1418), (1426, 1577), (1584, 1734), (1743, 1890), (1898, 2045)]

    private static let casualEdges: [Int] = [0, 161, 322, 483, 644, 858, 1031, 1202, 1374, 1546, 1718, 1932, 2093, 2254, 2415, 2576]

    private static func irregularCell(_ sheet: FaceSheetID, _ cell: Int) -> CGRect? {
        if sheet == .workers {
            if cell < 10 { let c = workerCols10[cell], r = workerRowBands[0]; return CGRect(x: c.0, y: r.0, width: c.1 - c.0 + 1, height: r.1 - r.0 + 1) }
            let k = cell - 10
            guard k < 80 else { return nil }
            let c = workerCols8[k % 8], r = workerRowBands[1 + k / 8]
            return CGRect(x: c.0, y: r.0, width: c.1 - c.0 + 1, height: r.1 - r.0 + 1)
        }
        guard cell < 110 else { return nil }
        let c = managerCols[cell % 10], r = managerRowBands[cell / 10]
        return CGRect(x: c.0, y: r.0, width: c.1 - c.0 + 1, height: r.1 - r.0 + 1)
    }

    private static func loadSheet(_ sheet: FaceSheetID) -> CGImage? {
        if let img = sheets[sheet] { return img }
        if missing.contains(sheet) { return nil }
        if let url = Bundle.main.url(forResource: fileName(sheet), withExtension: "jpg"),
           let src = CGImageSourceCreateWithURL(url as CFURL, nil),
           let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) {
            sheets[sheet] = img
            return img
        }
        missing.insert(sheet)
        return nil
    }

    static func has(_ key: FaceKey?) -> Bool {
        guard let key, key.cell >= 0, key.cell < key.sheet.cellCount else { return false }
        lock.lock(); defer { lock.unlock() }
        if let known = existing[key.sheet] { return known }
        let found = Bundle.main.url(forResource: fileName(key.sheet), withExtension: "jpg") != nil
        existing[key.sheet] = found
        return found
    }

    static func crop(_ key: FaceKey, maxPixel: Int) -> CGImage? {
        guard key.cell >= 0, key.cell < key.sheet.cellCount else { return nil }
        lock.lock(); defer { lock.unlock() }
        guard let sheet = loadSheet(key.sheet), let part = render(key, from: sheet) else { return nil }
        scheduleRelease()
        let side = max(1, min(maxPixel, part.width))
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(part, in: CGRect(x: 0, y: 0, width: side, height: side))
        return ctx.makeImage()
    }

    static func releaseSheets() {
        lock.lock(); defer { lock.unlock() }
        release?.cancel()
        release = nil
        sheets.removeAll()
    }

    private static func scheduleRelease() {
        release?.cancel()
        let item = DispatchWorkItem {
            lock.lock(); defer { lock.unlock() }
            sheets.removeAll()
            release = nil
        }
        release = item
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5, execute: item)
    }

    static func cropRect(sheet: FaceSheetID, cell: Int, sheetWidth: Int, sheetHeight: Int) -> CGRect {
        var box: CGRect
        var lean = 0.0
        switch sheet {
        case .casual:
            guard cell >= 0, cell < (casualEdges.count - 1) * 9 else { return .zero }
            let columns = casualEdges.count - 1
            let k = Double(sheetWidth) / Double(casualEdges[columns]), ch = Double(sheetHeight) / 9
            let left = casualEdges[cell % columns], right = casualEdges[cell % columns + 1]
            box = CGRect(x: Double(left) * k, y: Double(cell / columns) * ch, width: Double(right - left) * k, height: ch)
        case .suits:
            guard cell >= 0, cell < suitCols.count * suitRows.count else { return .zero }
            let k = Double(sheetWidth) / 2048
            let c = suitCols[cell % suitCols.count], r = suitRows[cell / suitCols.count]
            box = CGRect(x: Double(c.0) * k, y: Double(r.0) * k, width: Double(c.1 - c.0 + 1) * k, height: Double(r.1 - r.0 + 1) * k)
        case .workers, .managers:
            let k = Double(sheetWidth) / 1696
            guard let r = irregularCell(sheet, cell) else { return .zero }
            box = CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k)
            lean = sheet == .managers ? 0.25 : 0.1
        }
        let side = min(box.width, box.height) * 0.94
        let slack = box.height - side
        let cx = box.midX
        let cy = box.minY + side / 2 + slack * (0.5 - lean)
        return CGRect(x: (cx - side / 2).rounded(), y: (cy - side / 2).rounded(), width: side.rounded(), height: side.rounded())
    }

    private static func render(_ key: FaceKey, from sheet: CGImage) -> CGImage? {
        let rect = cropRect(sheet: key.sheet, cell: key.cell, sheetWidth: sheet.width, sheetHeight: sheet.height)
        return sheet.cropping(to: rect)
    }
}
