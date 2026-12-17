import SwiftUI
import UIKit

// ==========================================================================
// Colour + pattern picker.
//
//   1. Any colour at all — the system colour wheel plus a hex field, with
//      the original 30 swatches kept as one-tap presets.
//   2. Several colours per package (up to 6), not just one.
//   3. 20 patterns that say how those colours are painted. Every tile
//      previews the pattern in the colours actually chosen, so what you see
//      is what the sequence runs.
//
// Isotopes pick a single graph colour with no pattern (`singleColor`): the
// pattern grid and the multi-colour chips are hidden, and the result is
// always pattern "solid".
// ==========================================================================

@MainActor
struct ColorPickerSheet: View {
    let singleColor: Bool
    let onSelect: ([String], String) -> Void
    let onCancel: () -> Void

    @State private var colors: [String]
    @State private var activeIndex = 0
    @State private var pattern: String
    // Only set while the hex field is being typed in — nil means "show the
    // active colour", so half-typed input is never snapped back mid-word.
    @State private var hexDraft: String?
    @FocusState private var hexFocused: Bool

    init(initialColors: [String], initialPattern: String, singleColor: Bool,
         onSelect: @escaping ([String], String) -> Void, onCancel: @escaping () -> Void) {
        self.singleColor = singleColor
        self.onSelect = onSelect
        self.onCancel = onCancel
        _colors = State(initialValue: Hex.normalizeColors(initialColors))
        _pattern = State(initialValue: initialPattern.isEmpty ? "solid" : initialPattern)
    }

    private var active: String {
        colors.indices.contains(activeIndex) ? colors[activeIndex] : colors[0]
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(red: 5 / 255, green: 8 / 255, blue: 16 / 255).opacity(0.72)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onCancel)

                VStack(spacing: 0) {
                    toolbar
                    ScrollView {
                        content.padding(20)
                    }
                }
                .frame(maxWidth: 620)
                .frame(maxHeight: geo.size.height * 0.88)
                .fixedSize(horizontal: false, vertical: true)
                .background(Color.rasSurface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.rasBorder, lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 20, y: -10)
                .padding(20)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .transition(.opacity)
    }

    // ---- toolbar -------------------------------------------------------------------

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button("Cancel", action: onCancel)
                .font(.ras(15))
                .foregroundStyle(Color.rasTextSec)
            Spacer()
            Text(singleColor ? "GRAPH COLOUR" : "COLOUR & PATTERN")
                .font(.ras(10, .bold))
                .tracking(2)
                .foregroundStyle(Color.rasTextSec)
            Spacer()
            Button("Done", action: commit)
                .font(.ras(15, .bold))
                .foregroundStyle(Color.rasGreen)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.rasBorder).frame(height: 1) }
    }

    // ---- body ------------------------------------------------------------------------

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            preview
                .padding(.bottom, 20)

            label(singleColor ? "COLOUR" : "COLOURS",
                  hint: singleColor ? nil : "tap to edit · up to \(Hex.maxColors), blended by the pattern")

            if !singleColor {
                chips.padding(.bottom, 16)
            }

            editor.padding(.bottom, 16)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 10), spacing: 6) {
                ForEach(Patterns.presets, id: \.self) { hex in
                    Button {
                        setActive(hex)
                        hexDraft = nil
                    } label: {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color(hex: hex))
                            .frame(height: 26)
                            .overlay(RoundedRectangle(cornerRadius: 5)
                                .stroke(active == hex ? Color.white : Color.black.opacity(0.3),
                                        lineWidth: active == hex ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 24)

            if !singleColor {
                label("PATTERN", hint: "\(Patterns.all.count) fills, previewed in your colours")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(Patterns.all) { p in
                        let selected = pattern == p.id
                        Button {
                            pattern = p.id
                        } label: {
                            VStack(spacing: 5) {
                                PatternFill(pattern: p.id, colors: colors)
                                    .frame(height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.35), lineWidth: 1))
                                Text(p.name)
                                    .font(.ras(9))
                                    .foregroundStyle(selected ? Color.rasGreen : Color.rasTextSec)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .frame(minHeight: 22, alignment: .top)
                            }
                            .padding(4)
                            .background(Color.rasCard, in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9)
                                .stroke(selected ? Color.rasGreen : Color.clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // Live preview of exactly what the sequence will paint.
    private var preview: some View {
        ZStack(alignment: .bottomLeading) {
            if singleColor {
                Color(hex: colors[0])
            } else {
                PatternFill(pattern: pattern, colors: colors)
            }
            Text(singleColor
                 ? "#\(colors[0])"
                 : Patterns.name(pattern) + (colors.count > 1 ? " · \(colors.count) colours" : ""))
                .font(.ras(10, .bold))
                .tracking(1)
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 5))
                .padding(10)
        }
        .frame(height: 92)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rasBorder, lineWidth: 1))
    }

    private func label(_ text: String, hint: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text)
                .font(.ras(11, .bold))
                .tracking(1)
                .foregroundStyle(Color.rasTextSec)
            if let hint {
                Text(hint)
                    .font(.ras(10))
                    .foregroundStyle(Color.rasTextMuted)
            }
        }
        .padding(.bottom, 12)
    }

    // The chosen colours: tap one to edit it, ✕ to drop it, + to add.
    private var chips: some View {
        HStack(spacing: 10) {
            ForEach(Array(colors.enumerated()), id: \.offset) { i, hex in
                Button {
                    activeIndex = i
                    hexDraft = nil
                } label: {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(hex: hex))
                        .frame(width: 46, height: 40)
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(i == activeIndex ? Color.white : Color.black.opacity(0.35),
                                    lineWidth: i == activeIndex ? 2 : 1))
                }
                .buttonStyle(.plain)
                .overlay(alignment: .topTrailing) {
                    if colors.count > 1 {
                        Button {
                            removeColor(i)
                        } label: {
                            Text("✕")
                                .font(.ras(9))
                                .foregroundStyle(Color.rasTextSec)
                                .frame(width: 18, height: 18)
                                .background(Color.rasCard, in: Circle())
                                .overlay(Circle().stroke(Color.rasBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .offset(x: 6, y: -6)
                    }
                }
            }
            if colors.count < Hex.maxColors {
                Button(action: addColor) {
                    Text("+")
                        .font(.ras(20))
                        .foregroundStyle(Color.rasTextSec)
                        .frame(width: 46, height: 40)
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.rasBorder, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // The colour wheel and the hex field for the colour being edited.
    private var editor: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(hex: active))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rasBorder, lineWidth: 1))
                ColorPicker("Colour", selection: wheelBinding, supportsOpacity: false)
                    .labelsHidden()
            }
            .frame(width: 52, height: 42)

            TextField("", text: hexBinding, prompt: Text(Hex.defaultColor).foregroundColor(.rasTextMuted))
                .font(.rasMono(14))
                .tracking(1)
                .foregroundStyle(Color.rasText)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled(true)
                .focused($hexFocused)
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color.rasInputBg, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .stroke(hexFocused ? Color.rasGreen : Color.rasBorder, lineWidth: 1))
                .onChange(of: hexFocused) {
                    if !hexFocused { hexDraft = nil }
                }
        }
    }

    // ---- state changes ---------------------------------------------------------------

    private var wheelBinding: Binding<Color> {
        Binding(
            get: { Color(hex: active) },
            set: { newColor in
                var r: CGFloat = 0
                var g: CGFloat = 0
                var b: CGFloat = 0
                var a: CGFloat = 0
                UIColor(newColor).getRed(&r, green: &g, blue: &b, alpha: &a)
                setActive(Hex.fromRGB(r: Double(r), g: Double(g), b: Double(b)))
                hexDraft = nil
            }
        )
    }

    private var hexBinding: Binding<String> {
        Binding(
            get: { hexDraft ?? active },
            set: { raw in
                let digits = String(raw.filter { $0.isHexDigit }.prefix(6)).uppercased()
                hexDraft = digits
                if digits.count == 6 || digits.count == 3 { setActive(digits) }
            }
        )
    }

    private func setActive(_ hex: String) {
        let clean = Hex.clean(hex)
        guard colors.indices.contains(activeIndex) else { return }
        colors[activeIndex] = clean
    }

    private func addColor() {
        guard colors.count < Hex.maxColors else { return }
        colors.append(Hex.defaultColor)
        activeIndex = colors.count - 1
        hexDraft = nil
    }

    private func removeColor(_ index: Int) {
        guard colors.count > 1, colors.indices.contains(index) else { return }
        colors.remove(at: index)
        activeIndex = min(activeIndex, colors.count - 1)
        hexDraft = nil
    }

    private func commit() {
        let final = singleColor ? [colors[0]] : colors
        onSelect(Hex.normalizeColors(final), singleColor ? "solid" : pattern)
    }
}
