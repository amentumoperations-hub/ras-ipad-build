import SwiftUI
import UIKit
import PDFKit

// ==========================================================================
// Data Input building blocks: the editable package / isotope rows, the
// radiation value fields, and the image + PDF helpers.
//
// Numbers are edited as text (so "1." or "0.0" can be typed) and parsed on
// save, the way the web inputs work.
// ==========================================================================

struct PackageDraft: Identifiable, Equatable {
    var id: String
    var name: String
    var valueText: String
    var colors: [String]
    var pattern: String
    var units: Int

    init(_ entry: PackageEntry = PackageEntry()) {
        id = entry.id
        name = entry.name
        valueText = entry.value == 0 ? "" : jsNumber(entry.value)
        colors = entry.colors
        pattern = entry.pattern
        units = entry.units
    }

    var entry: PackageEntry {
        PackageEntry(id: id, name: name, colors: colors, pattern: pattern,
                     value: parseNumber(valueText), units: units)
    }
}

struct IsotopeDraft: Identifiable, Equatable {
    var id: String
    var label: String
    var valueText: String
    var axisMaxText: String
    var unit: String
    var color: String

    init(_ entry: IsotopeEntry = IsotopeEntry()) {
        id = entry.id
        label = entry.label
        valueText = entry.value == 0 ? "" : jsNumber(entry.value)
        axisMaxText = entry.axisMax == 0 ? "" : jsNumber(entry.axisMax)
        unit = entry.unit
        color = entry.color
    }

    var entry: IsotopeEntry {
        IsotopeEntry(id: id, label: label, value: parseNumber(valueText),
                     axisMax: parseNumber(axisMaxText), unit: unit, color: color)
    }
}

// ---- rows --------------------------------------------------------------------

struct PackageRowView: View {
    @Binding var pkg: PackageDraft
    let onSwatch: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            RASTextField(placeholder: "Package name", text: $pkg.name)
            RASTextField(placeholder: "0.00", text: $pkg.valueText, keyboard: .decimalPad)
                .frame(width: 100)

            // Previews the colours AND the pattern — wide enough that a
            // stripe or grain is readable at a glance.
            Button(action: onSwatch) {
                PatternFill(pattern: pkg.pattern, colors: pkg.colors)
                    .frame(width: 62, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rasBorder, lineWidth: 2))
            }
            .buttonStyle(RASScalePressStyle())
            .accessibilityLabel("\(Patterns.name(pkg.pattern)), \(pkg.colors.count) colours. Change")

            // Units 1–5: where the loading bar comes to rest in the sequence.
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { n in
                    let on = pkg.units == n
                    Button {
                        pkg.units = n
                    } label: {
                        Text("\(n)")
                            .font(.ras(13, .bold))
                            .foregroundStyle(on ? Color(hex: "06121D") : Color.rasTextSec)
                            .frame(width: 26, height: 34)
                            .background(on ? Color.rasGreen : Color.rasInputBg, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? Color.rasGreen : Color.rasBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            DeleteButton(action: onDelete)
        }
        .padding(9)
        .background(Color.rasInputBg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasBorder, lineWidth: 1))
    }
}

struct IsotopeRowView: View {
    @Binding var iso: IsotopeDraft
    let onSwatch: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            RASTextField(placeholder: "Isotope name e.g. Cs-137", text: $iso.label)
            // The value the trace settles on.
            RASTextField(placeholder: "Stop value", text: $iso.valueText, keyboard: .decimalPad)
                .frame(width: 100)
            // Top of the Y axis — blank auto-scales from the stop value.
            RASTextField(placeholder: "Y-axis max", text: $iso.axisMaxText, keyboard: .decimalPad)
                .frame(width: 100)
            RASTextField(placeholder: "Bq", text: $iso.unit)
                .frame(width: 70)

            Button(action: onSwatch) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(hex: iso.color))
                    .frame(width: 62, height: 34)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rasBorder, lineWidth: 2))
            }
            .buttonStyle(RASScalePressStyle())
            .accessibilityLabel("Graph colour #\(iso.color). Change")

            DeleteButton(action: onDelete)
        }
        .padding(9)
        .background(Color.rasInputBg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasBorder, lineWidth: 1))
    }
}

private struct DeleteButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("✕")
                .font(.ras(15))
                .foregroundStyle(Color.rasRed)
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove")
    }
}

struct RadField: View {
    let label: String
    let color: Color
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.ras(10, .bold))
                .tracking(1)
                .foregroundStyle(color)
            RASTextField(placeholder: "0.0000", text: $text, keyboard: .decimalPad)
        }
        .frame(maxWidth: .infinity)
    }
}

// ---- images & PDFs -------------------------------------------------------------

enum ImageEncoding {
    // Stores photos the way the web build does — a base64 data URL — but
    // downscaled and JPEG-compressed so a full-resolution iPad photo stays
    // well under the server's 15 MB request limit.
    static func dataURL(from data: Data, maxDimension: CGFloat = 2048) -> String? {
        guard let image = UIImage(data: data) else { return nil }
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: max(1, (size.width * scale).rounded()),
                            height: max(1, (size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.85) else { return nil }
        return "data:image/jpeg;base64," + jpeg.base64EncodedString()
    }

    static func image(fromDataURL string: String?) -> UIImage? {
        guard let string, !string.isEmpty else { return nil }
        let payload: Substring
        if let range = string.range(of: "base64,") {
            payload = string[range.upperBound...]
        } else {
            payload = Substring(string)
        }
        guard let data = Data(base64Encoded: String(payload), options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: data)
    }

    // Reads a file picked from the Files app (security-scoped).
    static func readPicked(_ url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }
}

enum PDFText {
    // PDFDocument(url:).string — the same extraction the original used.
    static func extract(_ url: URL) -> String? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let document = PDFDocument(url: url) else { return nil }
        return (document.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
