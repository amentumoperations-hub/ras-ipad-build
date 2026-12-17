import SwiftUI

// ==========================================================================
// Main Menu — the whole app as far as an operator is concerned: a clock,
// the radar rings and START. There is no Settings item in the sidebar and
// no route to it from here; the data this screen runs is whatever the admin
// loaded in the control panel.
// ==========================================================================

@MainActor
struct MainMenuView: View {
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var appState: AppState

    @State private var alert: AlertContent?
    @State private var isChecking = false
    @State private var glow = false

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(
                variant: .app,
                active: "main",
                items: [SidebarItem(id: "main", label: "Main", icon: "🏠", action: {})],
                onSignOut: {
                    appState.logout()
                    router.go(.appLogin)
                },
                footer: "v1.0.0"
            )

            VStack(spacing: 0) {
                topBar
                stage
                statusBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay { RASAlertOverlay(content: alert) }
    }

    // ---- top clock bar ---------------------------------------------------------

    private var topBar: some View {
        HStack {
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Self.clock(context.date))
                    .font(.ras(12, .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.rasTextMuted)
            }
        }
        .padding(.horizontal, 24)
        .frame(height: 50)
        .background(Color.rasSurface.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(Color.rasBorder).frame(height: 1) }
    }

    private static func clock(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.day, .month, .year, .hour, .minute, .second], from: d)
        return String(format: "%02d/%02d/%d, %02d:%02d:%02d",
                      c.day ?? 0, c.month ?? 0, c.year ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    // ---- centre stage ------------------------------------------------------------

    private var stage: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.rasGreen.opacity(glow ? 0.12 : 0.06), Color.rasGreen.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 297))
                .frame(width: 600, height: 600)
                .allowsHitTesting(false)

            ring(310, opacity: 0.09)
            ring(360, opacity: 0.06)
            ring(420, opacity: 0.03)

            VStack(spacing: 40) {
                Button(action: startAnalyser) {
                    VStack(spacing: 6) {
                        Text("START")
                            .font(.ras(32, .black))
                            .tracking(6)
                            .foregroundStyle(.white)
                        Text("ANALYSER")
                            .font(.ras(10, .semibold))
                            .tracking(4)
                            .foregroundStyle(Color.white.opacity(0.75))
                    }
                    .frame(width: 210, height: 210)
                    .background(Circle().fill(LinearGradient(colors: [.rasGreen, Color(hex: "0055CC")],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .shadow(color: Color.rasGreen.opacity(0.35), radius: 25)
                    .contentShape(Circle())
                }
                .buttonStyle(RASScalePressStyle())
                .disabled(isChecking)

                Text("Press START to begin the radiation analysis sequence")
                    .font(.ras(13))
                    .foregroundStyle(Color.rasTextMuted)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onAppear {
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                glow = true
            }
        }
    }

    private func ring(_ size: CGFloat, opacity: Double) -> some View {
        Circle()
            .stroke(Color.rasGreen, lineWidth: 1)
            .opacity(opacity)
            .frame(width: size, height: size)
            .allowsHitTesting(false)
    }

    // ---- bottom status bar -------------------------------------------------------

    private var statusBar: some View {
        let hasDevice = appState.activeSession != nil
        return HStack(spacing: 10) {
            Circle()
                .fill(hasDevice ? Color.rasGreen : Color.rasTextMuted)
                .frame(width: 8, height: 8)
            Text("STANDBY")
                .font(.ras(10, .bold))
                .tracking(2)
                .foregroundStyle(Color.rasGreen)
            Text("·")
                .foregroundStyle(Color.rasGreen)
            Text(hasDevice ? "Device: \(appState.activeSessionName ?? "")" : "No device loaded")
                .font(.ras(10))
                .foregroundStyle(Color.rasTextMuted)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 20)
        .frame(height: 34)
        .background(Color.rasSidebar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.rasBorder).frame(height: 1) }
    }

    // ---- START ---------------------------------------------------------------------

    // Re-reads the loaded session on the way in, so an admin loading a
    // device while an operator sits on this screen takes effect on the next
    // press of START without anyone signing out.
    private func startAnalyser() {
        guard !isChecking else { return }
        isChecking = true
        Task { @MainActor in
            defer { isChecking = false }
            do {
                let data = try await appState.refresh()
                if data.activeSession == nil {
                    showAlert(
                        title: "⚠  DEVICE NOT FOUND",
                        message: "No analysis device has been loaded for this terminal. Contact your system administrator to load a device before starting the sequence."
                    )
                    return
                }
                router.go(.simulation)
            } catch let error as APIError where error.status == 401 {
                router.go(.appLogin)
            } catch {
                showAlert(
                    title: "⚠  CONNECTION LOST",
                    message: "The terminal could not reach the analysis server. Check the connection and try again."
                )
            }
        }
    }

    private func showAlert(title: String, message: String) {
        alert = AlertContent(title: title, message: message, actions: [
            AlertAction(label: "OK", role: .cancel) { alert = nil },
        ])
    }
}
