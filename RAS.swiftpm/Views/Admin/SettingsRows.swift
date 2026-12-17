import SwiftUI

typealias RunAction = (String?, @escaping () async throws -> Void) -> Void

// ==========================================================================
// One saved session, with plain buttons instead of the old tap-count
// gestures. Tap the left part to expand it.
// ==========================================================================

struct SessionRow: View {
    let session: Session
    let isExpanded: Bool
    let isActive: Bool
    let onToggle: () -> Void
    let onLoad: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onToggle) {
                    HStack(spacing: 10) {
                        Text(session.dateLabel)
                            .font(.ras(13, .semibold))
                            .foregroundStyle(Color.rasText)
                        Text(session.timeLabel)
                            .font(.ras(10))
                            .foregroundStyle(Color.rasTextMuted)
                        if isActive {
                            Text("LOADED")
                                .font(.ras(9, .bold))
                                .foregroundStyle(Color.rasGreen)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.rasGreen.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                        }
                        Spacer(minLength: 8)
                        Text("▼")
                            .font(.ras(10))
                            .foregroundStyle(Color.rasTextMuted)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Button(isActive ? "Loaded" : "Load", action: onLoad)
                        .buttonStyle(RASMiniButtonStyle())
                        .disabled(isActive)
                    Button("Edit", action: onEdit)
                        .buttonStyle(RASMiniButtonStyle())
                    Button("Delete", action: onDelete)
                        .buttonStyle(RASMiniButtonStyle(danger: true))
                }
            }
            .padding(12)

            if isExpanded {
                detail
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
        }
        .background(Color.rasInputBg, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isExpanded ? Color.rasGreen.opacity(0.4) : Color.rasBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 12) {
            Rectangle().fill(Color.rasBorder).frame(height: 1)

            HStack(spacing: 10) {
                DetailBox(label: "Alpha (α)", value: session.alpha, color: .rasAlpha)
                DetailBox(label: "Beta (β)", value: session.beta, color: .rasBeta)
                DetailBox(label: "Gamma (γ)", value: session.gamma, color: .rasGamma)
            }

            if !session.packages.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    subLabel("PACKAGES")
                    FlowLayout(spacing: 6) {
                        ForEach(session.packages) { pkg in
                            HStack(spacing: 6) {
                                PatternFill(pattern: pkg.pattern, colors: pkg.colors)
                                    .frame(width: 22, height: 14)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.4), lineWidth: 1))
                                Text(pkg.name.isEmpty ? "Untitled" : pkg.name)
                                    .font(.ras(11, .semibold))
                                    .foregroundStyle(Color.rasText)
                                Text(String(format: "%.2f", pkg.value))
                                    .font(.ras(10))
                                    .foregroundStyle(Color.rasTextMuted)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.rasCard, in: Capsule())
                            .overlay(Capsule().stroke(Color.rasBorder, lineWidth: 1))
                        }
                    }
                }
            }

            if !session.isotopes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    subLabel("ISOTOPES")
                    ForEach(session.isotopes) { iso in
                        HStack {
                            Text(iso.label.isEmpty ? "Untitled" : iso.label)
                                .font(.ras(12))
                                .foregroundStyle(Color.rasText)
                            Spacer()
                            Text("\(String(format: "%.4f", iso.value)) \(iso.unit)")
                                .font(.ras(12, .semibold))
                                .foregroundStyle(Color.rasGreen)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.rasBg, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }

            if !session.impressions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    subLabel("IMPRESSIONS")
                    Text(session.impressions)
                        .font(.ras(11))
                        .foregroundStyle(Color.rasTextSec)
                        .lineLimit(4)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.rasBg, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private func subLabel(_ text: String) -> some View {
        Text(text)
            .font(.ras(9, .bold))
            .tracking(1)
            .foregroundStyle(Color.rasTextMuted)
    }
}

struct DetailBox: View {
    let label: String
    let value: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.ras(9, .bold))
                .tracking(1)
                .foregroundStyle(Color.rasTextMuted)
            Text(String(format: "%.4f", value))
                .font(.ras(14, .bold))
                .foregroundStyle(color)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.rasCard, in: RoundedRectangle(cornerRadius: 8))
    }
}

// Lays chips out left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width
            widest = max(widest, x)
            x += spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// ==========================================================================
// Accounts — one card per kind (app / admin).
// ==========================================================================

@MainActor
struct AccountsCard: View {
    @EnvironmentObject private var admin: AdminState

    let kind: AccountKind
    let title: String
    let hint: String
    let run: RunAction
    let confirm: (ConfirmRequest) -> Void

    @State private var newUsername = ""
    @State private var newPassword = ""

    private var canAdd: Bool {
        !newUsername.trimmingCharacters(in: .whitespaces).isEmpty && newPassword.count >= 4
    }

    var body: some View {
        let users = admin.users(kind)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.ras(14, .semibold))
                .foregroundStyle(Color.rasText)
            Text(hint)
                .font(.ras(11))
                .foregroundStyle(Color.rasTextSec)
                .lineSpacing(3)
                .padding(.bottom, 10)

            VStack(spacing: 6) {
                if users.isEmpty {
                    Text("None yet.")
                        .font(.ras(12))
                        .foregroundStyle(Color.rasTextMuted)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(users) { user in
                        UserRow(
                            user: user,
                            kind: kind,
                            isSelf: kind == .admin && user.username == admin.username,
                            isOnlyAdmin: kind == .admin && users.count == 1,
                            run: run,
                            confirm: confirm
                        )
                    }
                }
            }

            VStack(spacing: 12) {
                Rectangle().fill(Color.rasBorder).frame(height: 1)
                HStack(spacing: 8) {
                    RASTextField(placeholder: "New username", text: $newUsername)
                    RASTextField(placeholder: "Password (min 4)", text: $newPassword, secure: true, onSubmit: addUser)
                    Button("＋ Add", action: addUser)
                        .buttonStyle(RASOutlineButtonStyle(height: 42))
                        .disabled(!canAdd)
                }
            }
            .padding(.top, 12)
        }
        .rasCard()
    }

    private func addUser() {
        let username = newUsername.trimmingCharacters(in: .whitespaces)
        let password = newPassword
        guard canAdd else { return }
        let kind = kind
        run("\(username) added") { try await admin.createUser(kind, username: username, password: password) }
        newUsername = ""
        newPassword = ""
    }
}

@MainActor
struct UserRow: View {
    enum Mode { case password, rename }

    @EnvironmentObject private var admin: AdminState

    let user: AccountUser
    let kind: AccountKind
    let isSelf: Bool
    let isOnlyAdmin: Bool
    let run: RunAction
    let confirm: (ConfirmRequest) -> Void

    // Only one inline editor open at a time.
    @State private var mode: Mode?
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(user.username)
                    .font(.ras(13, .semibold))
                    .foregroundStyle(Color.rasText)
                    .lineLimit(1)
                if user.isDefault {
                    Text("STARTER PASSWORD")
                        .font(.ras(8, .bold))
                        .tracking(0.5)
                        .foregroundStyle(Color.rasOrange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.rasOrange.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
                }
                if isSelf {
                    Text("you")
                        .font(.ras(9))
                        .foregroundStyle(Color.rasTextMuted)
                }
                Spacer(minLength: 8)
                Button("Password") { open(.password) }
                    .buttonStyle(RASMiniButtonStyle())
                Button("Rename") { open(.rename) }
                    .buttonStyle(RASMiniButtonStyle())
                Button("Delete") {
                    let kind = kind
                    let user = user
                    confirm(ConfirmRequest(
                        title: "Delete \(user.username)?",
                        message: kind == .admin
                            ? "This account will no longer be able to open the control panel."
                            : "This account will no longer be able to sign into the app.",
                        onConfirm: {
                            run("\(user.username) deleted") { try await admin.deleteUser(kind, id: user.id) }
                        }
                    ))
                }
                .buttonStyle(RASMiniButtonStyle(danger: true))
                .disabled(isOnlyAdmin)
            }

            if let mode {
                HStack(spacing: 8) {
                    RASTextField(
                        placeholder: mode == .password ? "New password (min 4)" : "New username",
                        text: $draft,
                        secure: mode == .password,
                        onSubmit: submit
                    )
                    Button("Save", action: submit)
                        .buttonStyle(RASOutlineButtonStyle(height: 42))
                    Button("Cancel") {
                        self.mode = nil
                        draft = ""
                    }
                    .buttonStyle(RASMiniButtonStyle())
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(Color.rasInputBg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasBorder, lineWidth: 1))
    }

    private func open(_ next: Mode) {
        mode = next
        draft = next == .rename ? user.username : ""
    }

    private func submit() {
        let value = draft.trimmingCharacters(in: .whitespaces)
        guard let mode, !value.isEmpty else { return }
        let kind = kind
        let id = user.id
        if mode == .rename {
            run("Username changed") { try await admin.updateUser(kind, id: id, username: value) }
        } else {
            run("Password changed") { try await admin.updateUser(kind, id: id, password: value) }
        }
        self.mode = nil
        draft = ""
    }
}
