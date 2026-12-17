import SwiftUI

// ==========================================================================
// Reusable primitives — RASAccentButton / RASOutlineButton / RASTextField,
// the mini buttons, cards, section headers, spinner, toast and alert.
// ==========================================================================

// ---- buttons ---------------------------------------------------------------

struct RASAccentButtonStyle: ButtonStyle {
    var background: Color = .rasGreen
    var foreground: Color = .rasBtnText
    var height: CGFloat = 46
    var fontSize: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        AccentBody(configuration: configuration, style: self)
    }

    private struct AccentBody: View {
        let configuration: ButtonStyleConfiguration
        let style: RASAccentButtonStyle
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.ras(style.fontSize, .bold))
                .foregroundStyle(style.foreground)
                .frame(maxWidth: .infinity)
                .frame(height: style.height)
                .background(style.background, in: RoundedRectangle(cornerRadius: 8))
                .opacity(isEnabled ? 1 : 0.5)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
                .contentShape(Rectangle())
        }
    }
}

struct RASOutlineButtonStyle: ButtonStyle {
    var height: CGFloat = 38
    var foreground: Color = .rasText

    func makeBody(configuration: Configuration) -> some View {
        OutlineBody(configuration: configuration, style: self)
    }

    private struct OutlineBody: View {
        let configuration: ButtonStyleConfiguration
        let style: RASOutlineButtonStyle
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.ras(13, .medium))
                .foregroundStyle(style.foreground)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(height: style.height)
                .background(
                    configuration.isPressed ? Color.rasBtnHover : Color.rasBtnBg,
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasBorder, lineWidth: 1))
                .opacity(isEnabled ? 1 : 0.5)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
                .contentShape(Rectangle())
        }
    }
}

// Small inline action buttons used across sessions and accounts.
struct RASMiniButtonStyle: ButtonStyle {
    var danger = false

    func makeBody(configuration: Configuration) -> some View {
        MiniBody(configuration: configuration, danger: danger)
    }

    private struct MiniBody: View {
        let configuration: ButtonStyleConfiguration
        let danger: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let pressed = configuration.isPressed && isEnabled
            configuration.label
                .font(.ras(11, .semibold))
                .foregroundStyle(pressed ? (danger ? Color.rasRed : Color.rasText) : Color.rasTextSec)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(pressed ? Color.rasBtnHover : Color.rasBtnBg, in: RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(pressed && danger ? Color.rasRed : Color.rasBorder, lineWidth: 1)
                )
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Rectangle())
        }
    }
}

// Scales down a touch while held — the START button and similar.
struct RASScalePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
    }
}

// ---- text fields -------------------------------------------------------------

struct RASTextField: View {
    let placeholder: String
    @Binding var text: String
    var secure = false
    var keyboard: UIKeyboardType = .default
    var monospaced = false
    var onSubmit: () -> Void = {}

    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if secure {
                SecureField("", text: $text, prompt: prompt)
            } else {
                TextField("", text: $text, prompt: prompt)
                    .keyboardType(keyboard)
            }
        }
        .font(monospaced ? .rasMono(14) : .ras(14))
        .foregroundStyle(Color.rasText)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled(true)
        .focused($focused)
        .onSubmit(onSubmit)
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Color.rasInputBg, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(focused ? Color.rasGreen : Color.rasBorder, lineWidth: 1)
        )
    }

    private var prompt: Text {
        Text(placeholder).foregroundColor(.rasTextMuted)
    }
}

// ---- cards & headers ---------------------------------------------------------

struct RASCard: ViewModifier {
    var border: Color = .rasBorder
    var background: Color = .rasCard
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(border, lineWidth: 1))
    }
}

extension View {
    func rasCard(border: Color = .rasBorder, background: Color = .rasCard, padding: CGFloat = 16) -> some View {
        modifier(RASCard(border: border, background: background, padding: padding))
    }
}

struct SectionHeader: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.ras(13, .bold))
            .tracking(1.5)
            .foregroundStyle(Color.rasGreen)
    }
}

// ---- spinner -----------------------------------------------------------------

struct RASSpinner: View {
    var tint: Color = .rasGreen
    var track: Color = Color.white.opacity(0.25)
    var size: CGFloat = 26

    @State private var spinning = false

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: 3)
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .butt))
                .rotationEffect(.degrees(spinning ? 360 : 0))
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
                spinning = true
            }
        }
    }
}

// ---- toast ---------------------------------------------------------------------

// The "✔ <message>" pill. `bottomOffset` lets Data Input lift it above its
// fixed action bar (90) while Settings uses the default 24.
struct ToastView: View {
    let message: String?
    var bottomOffset: CGFloat = 24

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                if let message {
                    Text("✔ \(message)")
                        .font(.ras(13, .bold))
                        .foregroundStyle(Color.rasBtnText)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.rasGreen, in: RoundedRectangle(cornerRadius: 10))
                        .transition(.opacity.combined(with: .offset(y: 10)))
                        .id(message)
                }
            }
            .padding(.trailing, 24)
            .padding(.bottom, bottomOffset)
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: message)
    }
}

// Shows a message, then clears it after `duration` — the showToast(_:)
// pattern from Settings / Data Input.
@MainActor
final class ToastController: ObservableObject {
    @Published var message: String?
    private var task: Task<Void, Never>?
    private let duration: Double

    init(duration: Double = 2.5) {
        self.duration = duration
    }

    func show(_ text: String) {
        message = text
        task?.cancel()
        let seconds = duration
        task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }
}

// ---- alert ---------------------------------------------------------------------

struct AlertAction {
    enum Role { case normal, cancel, destructive }
    let label: String
    var role: Role = .normal
    let action: () -> Void
}

struct AlertContent {
    let title: String
    var message: String?
    let actions: [AlertAction]
}

// A styled stand-in for .alert(...) so it matches the rest of the UI —
// "DEVICE NOT FOUND", "End analysis?", the delete confirmations.
struct RASAlertOverlay: View {
    let content: AlertContent?

    var body: some View {
        ZStack {
            if let content {
                Color(red: 5 / 255, green: 8 / 255, blue: 16 / 255).opacity(0.6)
                    .ignoresSafeArea()
                    .transition(.opacity)

                VStack(spacing: 0) {
                    Text(content.title)
                        .font(.ras(15, .bold))
                        .foregroundStyle(Color.rasText)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)
                    if let message = content.message {
                        Text(message)
                            .font(.ras(13))
                            .foregroundStyle(Color.rasTextSec)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .padding(.bottom, 18)
                    }
                    let buttons = ForEach(Array(content.actions.enumerated()), id: \.offset) { _, item in
                        Button(action: item.action) {
                            Text(item.label)
                                .font(.ras(13, .semibold))
                                .foregroundStyle(color(for: item.role))
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Color.rasBtnBg, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasBorder, lineWidth: 1))
                        }
                        .buttonStyle(RASScalePressStyle())
                    }
                    if content.actions.count == 2 {
                        HStack(spacing: 8) { buttons }
                    } else {
                        VStack(spacing: 8) { buttons }
                    }
                }
                .padding(20)
                .frame(width: 320)
                .background(Color.rasSurface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rasBorder, lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 30, y: 20)
                .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: content?.title)
    }

    private func color(for role: AlertAction.Role) -> Color {
        switch role {
        case .destructive: return .rasRed
        case .cancel: return .rasText
        case .normal: return .rasGreen
        }
    }
}
