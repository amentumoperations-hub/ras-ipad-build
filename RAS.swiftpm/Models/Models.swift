import Foundation

// ==========================================================================
// Data models — the same JSON shape the web build and the Node server use,
// so a session saved on either side opens on the other.
//
// A package carries a LIST of colours plus a pattern id (not the single
// `colorHex` it once had). Decoding is lenient and lifts old records into
// the new shape, exactly like normalizePackage()/normalizeSession() on the
// web.
// ==========================================================================

func newID() -> String {
    UUID().uuidString.lowercased()
}

func isoNow() -> String {
    ISODates.fractional.string(from: Date())
}

enum ISODates {
    static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ string: String) -> Date {
        fractional.date(from: string) ?? plain.date(from: string) ?? Date()
    }
}

// ---- lenient decoding helpers ------------------------------------------------

extension KeyedDecodingContainer {
    func string(_ key: Key) -> String? {
        if let s = try? decodeIfPresent(String.self, forKey: key) { return s }
        if let d = try? decodeIfPresent(Double.self, forKey: key) { return jsNumber(d) }
        return nil
    }

    // Number(x) || 0
    func number(_ key: Key) -> Double {
        if let d = try? decodeIfPresent(Double.self, forKey: key), d.isFinite { return d }
        if let s = try? decodeIfPresent(String.self, forKey: key) { return parseNumber(s) }
        return 0
    }

    func bool(_ key: Key) -> Bool {
        if let b = try? decodeIfPresent(Bool.self, forKey: key) { return b }
        return false
    }

    func list<T: Decodable>(_ type: T.Type, _ key: Key) -> [T] {
        (try? decodeIfPresent([T].self, forKey: key)) ?? []
    }
}

// JS String(n): "1" for 1.0, "1.5" for 1.5.
func jsNumber(_ value: Double) -> String {
    if value == value.rounded(), abs(value) < 1e15 {
        return String(Int64(value))
    }
    return String(value)
}

// parseFloat-ish: reads the longest leading number, accepts "," as the
// decimal point (some iPad keyboards), and gives 0 for anything else.
func parseNumber(_ raw: String) -> Double {
    let text = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
    if let d = Double(text), d.isFinite { return d }
    var prefix = ""
    var seenDot = false
    var seenDigit = false
    for (i, ch) in text.enumerated() {
        if ch.isNumber {
            seenDigit = true
            prefix.append(ch)
        } else if ch == "." && !seenDot {
            seenDot = true
            prefix.append(ch)
        } else if (ch == "-" || ch == "+") && i == 0 {
            prefix.append(ch)
        } else {
            break
        }
    }
    guard seenDigit, let d = Double(prefix), d.isFinite else { return 0 }
    return d
}

// ---- package ---------------------------------------------------------------

struct PackageEntry: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var colors: [String]
    var pattern: String
    var value: Double
    var units: Int

    init(id: String = newID(), name: String = "", colors: [String] = [Hex.defaultColor],
         pattern: String = "solid", value: Double = 0, units: Int = 5) {
        self.id = id
        self.name = name
        self.colors = Hex.normalizeColors(colors)
        self.pattern = pattern
        self.value = value
        self.units = PackageEntry.clampUnits(Double(units))
    }

    static func clampUnits(_ value: Double) -> Int {
        let v = value.isFinite && value != 0 ? value.rounded() : 5
        return min(5, max(1, Int(v)))
    }

    enum CodingKeys: String, CodingKey {
        case id, name, colors, colorHex, pattern, value, units
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.string(.id).flatMap { $0.isEmpty ? nil : $0 } ?? newID()
        name = c.string(.name) ?? ""
        value = c.number(.value)
        let rawColors = c.list(String.self, .colors)
        let source = rawColors.isEmpty ? [c.string(.colorHex) ?? ""] : rawColors
        colors = Array(source.prefix(Hex.maxColors)).map { Hex.clean($0) }
        let p = c.string(.pattern) ?? ""
        pattern = p.isEmpty ? "solid" : p
        units = PackageEntry.clampUnits(c.number(.units))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(value, forKey: .value)
        try c.encode(colors, forKey: .colors)
        try c.encode(pattern, forKey: .pattern)
        try c.encode(units, forKey: .units)
    }
}

// ---- isotope ---------------------------------------------------------------

// `value` is where the trace comes to rest; `axisMax` is the top of the
// graph's Y axis (0 => the graph picks one from `value`).
struct IsotopeEntry: Identifiable, Codable, Equatable {
    var id: String
    var label: String
    var value: Double
    var axisMax: Double
    var unit: String
    var color: String

    init(id: String = newID(), label: String = "", value: Double = 0, axisMax: Double = 0,
         unit: String = "Bq", color: String = Hex.defaultColor) {
        self.id = id
        self.label = label
        self.value = value
        self.axisMax = axisMax
        self.unit = unit
        self.color = Hex.clean(color)
    }

    enum CodingKeys: String, CodingKey {
        case id, label, value, axisMax, unit, color
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.string(.id).flatMap { $0.isEmpty ? nil : $0 } ?? newID()
        label = c.string(.label) ?? ""
        value = c.number(.value)
        axisMax = c.number(.axisMax)
        unit = c.string(.unit) ?? "Bq"
        color = Hex.clean(c.string(.color))
    }
}

// ---- session ---------------------------------------------------------------

struct Session: Identifiable, Codable, Equatable {
    var id: String
    var createdAt: String
    var alpha: Double
    var beta: Double
    var gamma: Double
    var packages: [PackageEntry]
    var isotopes: [IsotopeEntry]
    var impressions: String
    // A data URL ("data:image/jpeg;base64,…"), same as the web build.
    var thermalImageBase64: String?

    init(id: String = newID(), createdAt: String = isoNow(), alpha: Double = 0, beta: Double = 0,
         gamma: Double = 0, packages: [PackageEntry] = [], isotopes: [IsotopeEntry] = [],
         impressions: String = "", thermalImageBase64: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.alpha = alpha
        self.beta = beta
        self.gamma = gamma
        self.packages = packages
        self.isotopes = isotopes
        self.impressions = impressions
        self.thermalImageBase64 = thermalImageBase64
    }

    enum CodingKeys: String, CodingKey {
        case id, createdAt, alpha, beta, gamma, packages, isotopes, impressions, thermalImageBase64
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.string(.id).flatMap { $0.isEmpty ? nil : $0 } ?? newID()
        createdAt = c.string(.createdAt).flatMap { $0.isEmpty ? nil : $0 } ?? isoNow()
        alpha = c.number(.alpha)
        beta = c.number(.beta)
        gamma = c.number(.gamma)
        packages = c.list(PackageEntry.self, .packages)
        isotopes = c.list(IsotopeEntry.self, .isotopes)
        impressions = c.string(.impressions) ?? ""
        thermalImageBase64 = c.string(.thermalImageBase64)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(alpha, forKey: .alpha)
        try c.encode(beta, forKey: .beta)
        try c.encode(gamma, forKey: .gamma)
        try c.encode(packages, forKey: .packages)
        try c.encode(isotopes, forKey: .isotopes)
        try c.encode(impressions, forKey: .impressions)
        // Always written, as null when empty — matches the web payload.
        try c.encode(thermalImageBase64, forKey: .thermalImageBase64)
    }

    // Caps applied on save — 10 packages, 6 isotopes, matching Data Input.
    func normalized() -> Session {
        var s = self
        s.packages = Array(packages.prefix(10))
        s.isotopes = Array(isotopes.prefix(6))
        return s
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                                 "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    // dd MMM yyyy
    var dateLabel: String {
        let parts = Calendar.current.dateComponents([.day, .month, .year], from: ISODates.parse(createdAt))
        let month = Session.months[max(0, min(11, (parts.month ?? 1) - 1))]
        return "\(String(format: "%02d", parts.day ?? 1)) \(month) \(parts.year ?? 2000)"
    }

    // HH:mm
    var timeLabel: String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: ISODates.parse(createdAt))
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    var label: String { "\(dateLabel) \(timeLabel)" }
}

// ---- accounts ----------------------------------------------------------------

enum AccountKind: String {
    case app, admin
}

// What the control panel is allowed to see about an account — never the hash.
struct AccountUser: Identifiable, Codable, Equatable {
    var id: String
    var username: String
    var isDefault: Bool
    var createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, username, isDefault, createdAt
    }

    init(id: String, username: String, isDefault: Bool, createdAt: String?) {
        self.id = id
        self.username = username
        self.isDefault = isDefault
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.string(.id) ?? newID()
        username = c.string(.username) ?? ""
        isDefault = c.bool(.isDefault)
        createdAt = c.string(.createdAt)
    }
}
