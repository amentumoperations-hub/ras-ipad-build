import SwiftUI

// ==========================================================================
// Control Panel — Settings, behind its own sign-in.
//
//   * LOADED DEVICE — the one session every operator runs when they press
//     START. With none loaded they get "DEVICE NOT FOUND".
//   * SAVED SESSIONS — expand to inspect, Load / Edit / Delete.
//   * ACCOUNTS — app accounts sign into the main app, admin accounts sign
//     in here. Both lists are managed from this screen.
//   * APPEARANCE, SYSTEM — as before; DATA SOURCE is iPad-only.
//
// The old triple-tap / quadruple-tap gestures are gone: they existed to
// hide destructive actions from operators, and operators cannot reach this
// screen at all any more, so these are plain labelled buttons.
// ==========================================================================

struct ConfirmRequest {
    let title: String
    let message: String
    let onConfirm: () -> Void
}

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var admin: AdminState

    @StateObject private var toast = ToastController(duration: 2.6)
    @State private var expandedId: String?
    @State private var confirm: ConfirmRequest?
    @State private var showDataSource = false

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(
                variant: .admin,
                active: "settings",
                items: [
                    SidebarItem(id: "settings", label: "Settings", icon: "⚙", action: {}),
                    SidebarItem(id: "input", label: "Data Input", icon: "🧪", action: { router.go(.input) }),
                ],
                onSignOut: {
                    admin.logout()
                    router.go(.adminLogin)
                },
                footer: "Build 1.1.0 · Control"
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    loadedDevice
                    savedSessions
                    accounts
                    appearance
                    system
                    dataSource
                }
                .padding(24)
                .frame(maxWidth: 900, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .refreshable { try? await admin.refresh() }
            .background(Color.rasBg)
        }
        .overlay { ToastView(message: toast.message) }
        .overlay { RASAlertOverlay(content: confirmAlert) }
        .sheet(isPresented: $showDataSource) { DataSourceSheet() }
        .task { try? await admin.refresh() }
    }

    // Runs a backend action and reports the outcome in the toast.
    private func run(_ success: String?, _ work: @escaping () async throws -> Void) {
        Task { @MainActor in
            do {
                try await work()
                if let success { toast.show(success) }
            } catch {
                toast.show(error.localizedDescription)
            }
        }
    }

    private func openInput(_ sessionId: String?) {
        admin.editTargetId = sessionId
        router.go(.input)
    }

    private var confirmAlert: AlertContent? {
        guard let confirm else { return nil }
        return AlertContent(title: confirm.title, message: confirm.message, actions: [
            AlertAction(label: "Cancel", role: .cancel) { self.confirm = nil },
            AlertAction(label: "Delete", role: .destructive) {
                let action = confirm.onConfirm
                self.confirm = nil
                action()
            },
        ])
    }

    // ---- loaded device -----------------------------------------------------------

    private var loadedDevice: some View {
        let active = admin.activeSession
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("LOADED DEVICE")
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(active?.label ?? "No device loaded")
                        .font(.ras(15, .bold))
                        .foregroundStyle(active == nil ? Color.rasOrange : Color.rasText)
                    Text(active.map { "\($0.packages.count) packages · \($0.isotopes.count) isotopes — this is what every operator runs when they press START." }
                         ?? "Operators pressing START will see DEVICE NOT FOUND. Load a session below.")
                        .font(.ras(12))
                        .foregroundStyle(Color.rasTextSec)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if active != nil {
                    Button("Unload") {
                        run("Device unloaded") { try await admin.setActiveSession(nil) }
                    }
                    .buttonStyle(RASOutlineButtonStyle())
                }
            }
            .rasCard(
                border: active == nil ? Color.rasOrange.opacity(0.5) : Color.rasGreen.opacity(0.4),
                // --ras-card with a 6% orange wash, as on the web.
                background: active == nil ? Color(hex: "282833") : .rasCard
            )
        }
    }

    // ---- sessions ----------------------------------------------------------------

    private var savedSessions: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SectionHeader("SAVED SESSIONS")
                Spacer()
                Button("＋ New Session") { openInput(nil) }
                    .buttonStyle(RASOutlineButtonStyle())
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Tap a session to see what is in it. “Load” makes it the one operators run.")
                    .font(.ras(11))
                    .foregroundStyle(Color.rasTextSec)
                    .padding(.bottom, 8)
                if admin.sessions.isEmpty {
                    Text("No saved sessions yet — start with “New Session”.")
                        .font(.ras(12))
                        .foregroundStyle(Color.rasTextMuted)
                        .padding(.vertical, 8)
                } else {
                    ForEach(admin.sessions) { session in
                        let isActive = admin.activeSessionId == session.id
                        SessionRow(
                            session: session,
                            isExpanded: expandedId == session.id,
                            isActive: isActive,
                            onToggle: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    expandedId = expandedId == session.id ? nil : session.id
                                }
                            },
                            onLoad: {
                                run("\(session.label) loaded") { try await admin.setActiveSession(session.id) }
                            },
                            onEdit: { openInput(session.id) },
                            onDelete: {
                                confirm = ConfirmRequest(
                                    title: "Delete this session?",
                                    message: "\(session.label) will be removed for good."
                                        + (isActive ? " It is the loaded device, so operators will see DEVICE NOT FOUND until you load another." : ""),
                                    onConfirm: {
                                        run("Session deleted") { try await admin.deleteSession(session.id) }
                                    }
                                )
                            }
                        )
                        .padding(.bottom, 8)
                    }
                }
            }
            .rasCard()
        }
    }

    // ---- accounts ----------------------------------------------------------------

    private var accounts: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("ACCOUNTS")
            AccountsCard(
                kind: .app,
                title: "App accounts",
                hint: "Sign in on the main screen. They see the main menu and the sequence — nothing else.",
                run: run,
                confirm: { confirm = $0 }
            )
            AccountsCard(
                kind: .admin,
                title: "Admin accounts",
                hint: "Sign in at the control panel. They can change everything on this screen.",
                run: run,
                confirm: { confirm = $0 }
            )
        }
    }

    // ---- appearance ----------------------------------------------------------------

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("APPEARANCE")
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(admin.lightTheme ? "Light Mode" : "Dark Mode")
                        .font(.ras(14, .semibold))
                        .foregroundStyle(Color.rasText)
                    Text("Switch between dark and light interface")
                        .font(.ras(12))
                        .foregroundStyle(Color.rasTextSec)
                }
                Spacer()
                Button(admin.lightTheme ? "Switch to Dark" : "Switch to Light") {
                    let next = !admin.lightTheme
                    run(nil) { try await admin.setLightTheme(next) }
                }
                .buttonStyle(RASAccentButtonStyle(height: 40))
                .frame(width: 150)
            }
            .rasCard()
        }
    }

    // ---- system ----------------------------------------------------------------------

    private var system: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("SYSTEM")
            VStack(alignment: .leading, spacing: 8) {
                Text("Radiation Analysis System")
                    .font(.ras(14, .semibold))
                    .foregroundStyle(Color.rasText)
                Text("Version 1.1.0 · Control panel · One shared dataset\nTimeline engine: 8-phase sequential analysis\nSequence ends at Impressions — report prepared separately")
                    .font(.ras(12))
                    .foregroundStyle(Color.rasTextSec)
                    .lineSpacing(5)
            }
            .rasCard()
        }
    }

    private var dataSource: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("DATA SOURCE")
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(DataSource.label)
                        .font(.ras(14, .semibold))
                        .foregroundStyle(Color.rasText)
                        .lineLimit(1)
                    Text(DataSource.isLocal
                         ? "Sessions and accounts are stored on this iPad."
                         : "Shared with the web app on this server.")
                        .font(.ras(12))
                        .foregroundStyle(Color.rasTextSec)
                }
                Spacer()
                Button("Change") { showDataSource = true }
                    .buttonStyle(RASOutlineButtonStyle())
            }
            .rasCard()
        }
    }
}
