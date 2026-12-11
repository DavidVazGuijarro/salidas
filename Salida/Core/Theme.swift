import SwiftUI
import SpriteKit

/// Color simple y Codable que sirve igual para SwiftUI, SpriteKit y CoreGraphics.
struct RGB: Hashable, Codable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    var color: Color { Color(red: r, green: g, blue: b) }
    var sk: SKColor { SKColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1) }
    var cg: CGColor { CGColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1) }

    /// Multiplica el brillo (f > 1 aclara, f < 1 oscurece).
    func shade(_ f: Double) -> RGB {
        RGB(min(1, r * f), min(1, g * f), min(1, b * f))
    }
}

enum Theme {
    static let bg = RGB(0.04, 0.05, 0.07)
    static let panel = RGB(0.09, 0.11, 0.14)
    static let panelLight = RGB(0.15, 0.17, 0.21)
    static let sign = RGB(0.0, 0.52, 0.34)
    static let signDark = RGB(0.0, 0.36, 0.24)
    static let amber = RGB(1.0, 0.76, 0.18)
    static let danger = RGB(0.90, 0.22, 0.22)
    static let asphalt = RGB(0.15, 0.16, 0.18)
    static let grass = RGB(0.12, 0.30, 0.17)
}
