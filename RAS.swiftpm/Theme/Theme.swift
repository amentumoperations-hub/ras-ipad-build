import SwiftUI

// ==========================================================================
// RAS Color Theme — the same hex values as the web build's theme.css (which
// was itself copied from the original Theme.swift). Do not change them.
// ==========================================================================

extension Color {
    init(hex: String, opacity: Double = 1) {
        let rgb = RGB(hex)
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: opacity)
    }

    static let rasBg = Color(hex: "0A0F1E")
    static let rasSurface = Color(hex: "111827")
    static let rasCard = Color(hex: "1A2236")
    static let rasSidebar = Color(hex: "0D1526")
    static let rasInputBg = Color(hex: "1E2A3A")
    static let rasBorder = Color(hex: "2A3A55")
    static let rasHover = Color(hex: "1F2D42")
    static let rasText = Color(hex: "EEF2FF")
    static let rasTextSec = Color(hex: "8899BB")
    static let rasTextMuted = Color(hex: "445566")
    static let rasBtnBg = Color(hex: "1A2A45")
    static let rasBtnHover = Color(hex: "223355")
    static let rasGreen = Color(hex: "00C882")
    static let rasBlue = Color(hex: "0099FF")
    static let rasRed = Color(hex: "FF4444")
    static let rasPurple = Color(hex: "AA44FF")
    static let rasOrange = Color(hex: "FF8800")
    static let rasAlpha = Color(hex: "0099FF")
    static let rasBeta = Color(hex: "FF4444")
    static let rasGamma = Color(hex: "00C882")
    static let rasBtnText = Color(hex: "080F1C")
    static let rasAdminInk = Color(hex: "1A0D00")
}

// A plain sRGB triple. The canvas drawings work in these so they can build
// a colour at any opacity without going back through a hex string.
struct RGB: Equatable, Hashable {
    let r: Double
    let g: Double
    let b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(_ hex: String) {
        let clean = Hex.clean(hex)
        let value = UInt32(clean, radix: 16) ?? 0x00C882
        r = Double((value >> 16) & 0xFF) / 255
        g = Double((value >> 8) & 0xFF) / 255
        b = Double(value & 0xFF) / 255
    }

    func color(_ opacity: Double = 1) -> Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: max(0, min(1, opacity)))
    }

    static let green = RGB("00C882")
    static let cyan = RGB("00D4FF")
    static let blue = RGB("0099FF")
    static let red = RGB("FF4444")
    static let orange = RGB("FF8800")
    static let purple = RGB("AA44FF")
    static let white = RGB("FFFFFF")
}

// Fonts: SwiftUI points ≈ the web build's CSS px, so the sizes carry over 1:1.
extension Font {
    static func ras(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static func rasMono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}
