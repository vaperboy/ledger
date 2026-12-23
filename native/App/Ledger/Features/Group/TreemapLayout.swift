import CoreGraphics

struct TreemapTile: Equatable {
    var ids: [Int]
    var value: Double
    var frame: CGRect

    var isRest: Bool { ids.count > 1 }
}

enum TreemapLayout {
    static let minSide: CGFloat = 84
    static let gap: CGFloat = 6

    static func tiles(_ items: [(id: Int, value: Double)], in size: CGSize, minSide: CGFloat = TreemapLayout.minSide, gap: CGFloat = TreemapLayout.gap) -> [TreemapTile] {
        guard !items.isEmpty, size.width > 0, size.height > 0 else { return [] }
        let sorted: [(id: Int, value: Double)] = items.map { (id: $0.id, value: max(1, $0.value)) }.sorted { $0.value > $1.value }
        let count: Int = sorted.count
        if let out = few(sorted, in: size, minSide: minSide, gap: gap) { return out }
        var shown: Int = count
        while shown >= 0 {
            if shown == count || count - shown >= 2 {
                var groups: [(ids: [Int], value: Double)] = sorted.prefix(shown).map { (ids: [$0.id], value: $0.value) }
                if shown < count {
                    let rest = sorted.dropFirst(shown)
                    groups.append((ids: rest.map { $0.id }, value: rest.reduce(0) { $0 + $1.value }))
                }
                if let out = fit(groups, in: size, minSide: minSide, gap: gap, anyFloor: groups.count <= 2) { return out }
            }
            shown -= 1
        }
        return [TreemapTile(ids: sorted.map { $0.id }, value: sorted.reduce(0) { $0 + $1.value }, frame: CGRect(origin: .zero, size: size))]
    }

    static func split(_ length: CGFloat, _ first: Double, _ second: Double, minSide: CGFloat, gap: CGFloat) -> (first: CGFloat, second: CGFloat) {
        let room: CGFloat = length - gap
        let share: CGFloat = room * CGFloat(second / (first + second))
        let small: CGFloat = min(max(share, minSide), room - minSide)
        return (first: room - small, second: small)
    }

    private static func few(_ sorted: [(id: Int, value: Double)], in size: CGSize, minSide: CGFloat, gap: CGFloat) -> [TreemapTile]? {
        let least: CGFloat = minSide * 2 + gap
        guard size.width >= least, size.height >= minSide, sorted.count == 2 || (sorted.count == 3 && size.height >= least) else { return nil }
        let rest: Double = sorted.dropFirst().reduce(0) { $0 + $1.value }
        let columns = split(size.width, sorted[0].value, rest, minSide: minSide, gap: gap)
        var out: [TreemapTile] = [TreemapTile(ids: [sorted[0].id], value: sorted[0].value,
                                              frame: CGRect(x: 0, y: 0, width: columns.first, height: size.height))]
        let x: CGFloat = columns.first + gap
        if sorted.count == 2 {
            out.append(TreemapTile(ids: [sorted[1].id], value: sorted[1].value, frame: CGRect(x: x, y: 0, width: columns.second, height: size.height)))
        } else {
            let rows = split(size.height, sorted[1].value, sorted[2].value, minSide: minSide, gap: gap)
            out.append(TreemapTile(ids: [sorted[1].id], value: sorted[1].value, frame: CGRect(x: x, y: 0, width: columns.second, height: rows.first)))
            out.append(TreemapTile(ids: [sorted[2].id], value: sorted[2].value,
                                   frame: CGRect(x: x, y: rows.first + gap, width: columns.second, height: rows.second)))
        }
        return out
    }

    private static func fit(_ groups: [(ids: [Int], value: Double)], in size: CGSize, minSide: CGFloat, gap: CGFloat, anyFloor: Bool) -> [TreemapTile]? {
        let total: Double = groups.reduce(0) { $0 + $1.value }
        var floor: Double = Double(minSide * minSide) / Double(size.width * size.height)
        let ceiling: Double = 1 / Double(groups.count)
        while true {
            let used: Double = min(floor, ceiling)
            let raised: [Double] = groups.map { max($0.value, used * total) }
            if !anyFloor && raised.reduce(0, +) > total * 1.25 { return nil }
            let frames: [CGRect] = squarify(raised, in: CGRect(origin: .zero, size: CGSize(width: size.width + gap, height: size.height + gap)))
                .map { CGRect(x: $0.minX, y: $0.minY, width: max(0, $0.width - gap), height: max(0, $0.height - gap)) }
            if frames.allSatisfy({ min($0.width, $0.height) >= minSide - 0.5 }) {
                return zip(groups, frames).map { TreemapTile(ids: $0.0.ids, value: $0.0.value, frame: $0.1) }
            }
            if used >= ceiling { return nil }
            floor *= 1.2
        }
    }

    static func squarify(_ values: [Double], in rect: CGRect) -> [CGRect] {
        let total: Double = values.reduce(0, +)
        guard total > 0 else { return values.map { _ in .zero } }
        let scale: Double = Double(rect.width * rect.height) / total
        let areas: [Double] = values.map { $0 * scale }
        var out: [CGRect] = []
        var free: CGRect = rect
        var start: Int = 0
        while start < areas.count {
            let side: Double = Double(min(free.width, free.height))
            var end: Int = start + 1
            var best: Double = worst(areas[start..<end], side: side)
            while end < areas.count {
                let next: Double = worst(areas[start..<(end + 1)], side: side)
                if next > best { break }
                best = next
                end += 1
            }
            let row = areas[start..<end]
            let sum: Double = row.reduce(0, +)
            if free.width >= free.height {
                let width: CGFloat = free.height > 0 ? CGFloat(sum) / free.height : 0
                var y: CGFloat = free.minY
                for a in row {
                    let height: CGFloat = width > 0 ? CGFloat(a) / width : 0
                    out.append(CGRect(x: free.minX, y: y, width: width, height: height))
                    y += height
                }
                free = CGRect(x: free.minX + width, y: free.minY, width: max(0, free.width - width), height: free.height)
            } else {
                let height: CGFloat = free.width > 0 ? CGFloat(sum) / free.width : 0
                var x: CGFloat = free.minX
                for a in row {
                    let width: CGFloat = height > 0 ? CGFloat(a) / height : 0
                    out.append(CGRect(x: x, y: free.minY, width: width, height: height))
                    x += width
                }
                free = CGRect(x: free.minX, y: free.minY + height, width: free.width, height: max(0, free.height - height))
            }
            start = end
        }
        return out
    }

    private static func worst(_ row: ArraySlice<Double>, side: Double) -> Double {
        let sum: Double = row.reduce(0, +)
        guard sum > 0, side > 0, let high = row.max(), let low = row.min(), low > 0 else { return .greatestFiniteMagnitude }
        return max(side * side * high / (sum * sum), sum * sum / (side * side * low))
    }
}
