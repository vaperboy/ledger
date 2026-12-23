import SwiftUI

struct PlateInsets: Codable, Equatable, Sendable {
    var top: Double
    var leading: Double
    var bottom: Double
    var trailing: Double

    static let table: [String: PlateInsets] = {
        guard let root = Bundle.main.resourcePath,
              let raw = FileManager.default.contents(atPath: root + "/Content/plate_insets.json"),
              let found = try? JSONDecoder().decode([String: PlateInsets].self, from: raw) else { return [:] }
        return found
    }()

    static func of(_ source: ArtSource) -> PlateInsets? {
        guard case .file(let url) = source else { return nil }
        return table[url.deletingPathExtension().lastPathComponent]
    }

    func area(in bounds: CGRect) -> CGRect {
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        guard bounds.width > 0, bounds.height > 0 else { return whole }
        let left: CGFloat = (CGFloat(leading) - bounds.minX) / bounds.width
        let right: CGFloat = (1 - CGFloat(trailing) - bounds.minX) / bounds.width
        let up: CGFloat = (CGFloat(top) - bounds.minY) / bounds.height
        let down: CGFloat = (1 - CGFloat(bottom) - bounds.minY) / bounds.height
        guard right > left, down > up else { return whole }
        return CGRect(x: left, y: up, width: right - left, height: down - up).intersection(whole)
    }
}
