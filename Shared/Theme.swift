import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }

    /// Light / dark pair that follows the window's appearance.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in
            ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

/// Design tokens from the canvas.
enum T {
    static let bg = Color.dyn(0xFFFFFF, 0x0F0F11)
    static let side = Color.dyn(0xF7F7F8, 0x151518)
    static let text = Color.dyn(0x18181B, 0xF4F4F5)
    static let sub = Color.dyn(0x6B6B73, 0xA1A1AA)
    static let mute = Color.dyn(0xA1A1AA, 0x63636B)
    static let line = Color.dyn(0xEDEDF0, 0x222227)
    static let fill = Color.dyn(0xF1F1F3, 0x1E1E22)
    static let card = Color.dyn(0xFFFFFF, 0x1C1C20)
    static let ink = Color.dyn(0x18181B, 0xF4F4F5)
    static let inkText = Color.dyn(0xFFFFFF, 0x0F0F11)
    static let red = Color(hex: 0xE5484D)
    static let heat: [Color] = [
        Color.dyn(0xEBEBEE, 0x26262A),
        Color.dyn(0xD4D4D8, 0x3A3A41),
        Color.dyn(0xA1A1AA, 0x62626B),
        Color.dyn(0x18181B, 0xF4F4F5),
    ]

    static func heatColor(_ level: Int) -> Color {
        level < 0 ? heat[0] : heat[min(level, 3)]
    }
}

enum Palette {
    static let keys = ["blue", "teal", "green", "yellow", "orange", "red", "purple", "graphite"]
    private static let hex: [String: UInt32] = [
        "blue": 0x2F6FEB, "teal": 0x0E9384, "green": 0x3BA55C, "yellow": 0xD69E00,
        "orange": 0xF2700F, "red": 0xE5484D, "purple": 0x8E4EC6, "graphite": 0x71717A,
    ]
    static func color(_ key: String) -> Color { Color(hex: hex[key] ?? 0x2F6FEB) }
    static func name(_ key: String) -> String { key.prefix(1).uppercased() + key.dropFirst() }
}
