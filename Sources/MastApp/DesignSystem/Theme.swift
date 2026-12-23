import SwiftUI

/// Dark at all hours: Mast must never light up a room.
enum Ink {
    static let ground = Color(hex: 0x11161D)
    static let raised = Color(hex: 0x171D26)
    static let faint = Color(hex: 0x202833)
    static let line = Color(hex: 0x28313D)
    static let text = Color(hex: 0xE8EBEE)
    static let soft = Color(hex: 0x95A1AF)
    static let signal = Color(hex: 0xF0C850)
    static let night = Color(hex: 0x8FAEF5)
    static let stop = Color(hex: 0xFF8A73)
    static let screen = Color(hex: 0x07090D)
}

enum Space {
    static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 14, l: CGFloat = 22, xl: CGFloat = 36
}

enum Radius { static let row: CGFloat = 5, pass: CGFloat = 12 }

/// The system font: group names can be in any language, and a bundled font would mix two faces in one line.
enum Face {
    static func text(_ size: CGFloat = 14, strong: Bool = false) -> Font {
        .system(size: size - 0.5, weight: strong ? .medium : .regular).monospacedDigit()
    }
    static func figure(_ size: CGFloat) -> Font { .system(size: size * 0.92, weight: .medium).width(.condensed).monospacedDigit() }
}

func isEvening(_ d: Date = Date()) -> Bool { let h = Calendar.current.component(.hour, from: d); return h >= 20 || h < 7 }

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

func clock(_ t: TimeInterval) -> String {
    let s = max(0, Int(t.rounded(.up)))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

func hhmm(_ d: Date) -> String {
    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
    return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
}
