import Foundation

// ==========================================================================
// Hex colour helpers — the same rules as utils/patterns.js on the web, so a
// colour typed on either side normalises to the same 6-digit string.
// ==========================================================================

enum Hex {
    static let defaultColor = "00C882"
    static let maxColors = 6

    // Strips anything that is not a hex digit, upper-cases, and accepts the
    // 3-digit shorthand people type by hand (#0f8 -> 00FF88).
    static func clean(_ value: String?, fallback: String = defaultColor) -> String {
        let digits = String((value ?? "").filter { $0.isHexDigit }.prefix(6)).uppercased()
        if digits.count == 6 { return digits }
        if digits.count == 3 { return digits.map { "\($0)\($0)" }.joined() }
        return fallback
    }

    static func rgb255(_ hex: String) -> (Int, Int, Int) {
        let value = Int(clean(hex), radix: 16) ?? 0x00C882
        return ((value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF)
    }

    // Perceived brightness, 0..1 — decides whether a derived colour should
    // go lighter or darker so it stays visible either way.
    static func luminance(_ hex: String) -> Double {
        let (r, g, b) = rgb255(hex)
        return (0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)) / 255
    }

    // amount: -1 fully black .. +1 fully white
    static func shade(_ hex: String, _ amount: Double) -> String {
        let (r, g, b) = rgb255(hex)
        func mix(_ channel: Int) -> Int {
            let c = Double(channel)
            let v = amount >= 0 ? (c + (255 - c) * amount).rounded() : (c * (1 + amount)).rounded()
            return max(0, min(255, Int(v)))
        }
        return String(format: "%02X%02X%02X", mix(r), mix(g), mix(b))
    }

    // A partner colour that reads clearly against `hex` whichever end of the
    // scale it sits at.
    static func contrastPartner(_ hex: String) -> String {
        luminance(hex) > 0.55 ? shade(hex, -0.55) : shade(hex, 0.5)
    }

    static func normalizeColors(_ colors: [String]?) -> [String] {
        let list = (colors ?? [])
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .prefix(maxColors)
            .map { clean($0) }
        return list.isEmpty ? [defaultColor] : Array(list)
    }

    static func fromRGB(r: Double, g: Double, b: Double) -> String {
        func byte(_ v: Double) -> Int { max(0, min(255, Int((v * 255).rounded()))) }
        return String(format: "%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}

// ==========================================================================
// Package fill patterns — the 20 ids and names. The drawing lives in
// PatternFill.swift; every pattern is a pure function of the colour list,
// so the picker preview, the Data Input swatch, the session chips and the
// simulation all render the same thing.
// ==========================================================================

struct PatternInfo: Identifiable, Hashable {
    let id: String
    let name: String
}

enum Patterns {
    static let all: [PatternInfo] = [
        PatternInfo(id: "solid", name: "Solid"),
        PatternInfo(id: "blend", name: "Blend"),
        PatternInfo(id: "blend-radial", name: "Radial Blend"),
        PatternInfo(id: "blend-conic", name: "Conic Blend"),
        PatternInfo(id: "mesh", name: "Mesh Blend"),
        PatternInfo(id: "marble", name: "Marble"),
        PatternInfo(id: "grain-fine", name: "Fine Grain"),
        PatternInfo(id: "grain-coarse", name: "Coarse Grain"),
        PatternInfo(id: "static", name: "Static"),
        PatternInfo(id: "speckle", name: "Speckle"),
        PatternInfo(id: "stripes-diagonal", name: "Diagonal Stripes"),
        PatternInfo(id: "bands-vertical", name: "Vertical Bands"),
        PatternInfo(id: "bands-horizontal", name: "Horizontal Bands"),
        PatternInfo(id: "pinstripe", name: "Pinstripe"),
        PatternInfo(id: "checker", name: "Checker"),
        PatternInfo(id: "dots", name: "Dots"),
        PatternInfo(id: "grid", name: "Grid"),
        PatternInfo(id: "crosshatch", name: "Crosshatch"),
        PatternInfo(id: "chevron", name: "Chevron"),
        PatternInfo(id: "scales", name: "Scales"),
    ]

    static func info(_ id: String) -> PatternInfo {
        all.first { $0.id == id } ?? all[0]
    }

    static func name(_ id: String) -> String {
        info(id).name
    }

    // The original 30-swatch palette, kept as one-tap presets in the picker.
    static let presets: [String] = [
        "FF0000", "FF4444", "FF8800", "FFAA00", "FFDD00", "FFFF00",
        "AAFF00", "44FF88", "00FF88", "00C882", "00FFCC", "00DDFF",
        "00AAFF", "0066FF", "0033CC", "4400FF", "8800FF", "AA44FF",
        "CC44FF", "FF44FF", "FF44AA", "FF0066", "FFFFFF", "CCCCCC",
        "999999", "666666", "333333", "111111", "1A2236", "0A0F1E",
    ]
}
