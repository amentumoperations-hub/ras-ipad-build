import SwiftUI

// ==========================================================================
// The two sign-in doors.
//
//   .app    — app accounts → main menu + simulation. No sign-up here and
//             no visible link to the control panel; accounts are issued by
//             an administrator.
//   .admin  — the only door into Settings. Deliberately orange instead of
//             green so it is obvious at a glance which door you are at.
//             Reached by holding the ☢ logo on the app sign-in for 3s.
// ==========================================================================

@MainActor
struct LoginView: View {
    enum Variant { case app, admin }

    let variant: Variant

    @EnvironmentObject private var router: Router
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var adminState: AdminState

    @State private var username = ""
    @State private var password = ""
    @State private var showDataSource = false
    @State private var holding = false

    private var isAdmin: Bool { variant == .admin }
    private var isLoggingIn: Bool { isAdmin ? adminState.isLoggingIn : appState.isLoggingIn }
    private var loginError: String? { isAdmin ? adminState.loginError : appState.loginError }
    private var accent: Color { isAdmin ? .rasOrange : .rasGreen }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                card
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(background.ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            if isAdmin {
                Button {
                    adminState.loginError = nil
                    router.go(.appLogin)
                } label: {
                    Text("← App sign-in")
                        .font(.ras(12, .medium))
                        .foregroundStyle(Color.rasTextMuted)
                        .padding(16)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) {
            if isAdmin {
                Button {
                    showDataSource = true
                } label: {
                    Text("Data source: \(DataSource.label)  ·  Change")
                        .font(.ras(11))
                        .foregroundStyle(Color.rasTextMuted)
                        .lineLimit(1)
                        .padding(16)
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showDataSource) {
            DataSourceSheet()
        }
        .onAppear {
            // Already signed in on this side: drop straight back in.
            if isAdmin, adminState.isSignedIn { router.go(.settings) }
            if !isAdmin, appState.isSignedIn { router.go(.mainMenu) }
        }
    }

    @ViewBuilder
    private var background: some View {
        if isAdmin {
            ZStack {
                Color.rasBg
                RadialGradient(colors: [Color.rasOrange.opacity(0.07), .clear],
                               center: .top, startRadius: 0, endRadius: 700)
            }
        } else {
            Color.rasBg
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            logo
                .padding(.bottom, 20)

            Text(isAdmin ? "CONTROL PANEL" : "RADIATION ANALYSIS")
                .font(.ras(20, .semibold))
                .tracking(3)
                .foregroundStyle(Color.rasText)
                .multilineTextAlignment(.center)

            Text(isAdmin ? "RESTRICTED ACCESS" : "SYSTEM v1.0")
                .font(.ras(10, .bold))
                .tracking(6)
                .foregroundStyle(accent)
                .padding(.top, 4)
                .padding(.bottom, 34)

            field(isAdmin ? "ADMIN USERNAME" : "USERNAME") {
                RASTextField(placeholder: isAdmin ? "Admin username" : "Your username", text: $username)
                    .textContentType(.username)
            }
            .padding(.bottom, 14)

            field(isAdmin ? "ADMIN PASSWORD" : "PASSWORD") {
                RASTextField(placeholder: isAdmin ? "Admin password" : "Your password",
                             text: $password, secure: true, onSubmit: submit)
                    .textContentType(.password)
            }

            if let loginError {
                Text(loginError)
                    .font(.ras(12))
                    .foregroundStyle(Color.rasRed)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
            }

            Button(action: submit) {
                Text(isLoggingIn
                     ? (isAdmin ? "VERIFYING…" : "CONNECTING…")
                     : (isAdmin ? "UNLOCK CONTROL PANEL" : "ENTER SYSTEM"))
            }
            .buttonStyle(RASAccentButtonStyle(
                background: accent,
                foreground: isAdmin ? .rasAdminInk : .rasBtnText))
            .disabled(isLoggingIn)
            .padding(.top, 20)

            Text(isAdmin
                 ? "This screen configures the data every operator sees. It is not reachable from inside the app."
                 : "Accounts are issued by your system administrator.")
                .font(.ras(10))
                .foregroundStyle(Color.rasTextMuted)
                .multilineTextAlignment(.center)
                .padding(.top, 12)
        }
        .padding(.horizontal, 44)
        .padding(.bottom, 44)
        .frame(maxWidth: 420)
    }

    private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.ras(10, .bold))
                .tracking(1.5)
                .foregroundStyle(Color.rasTextSec)
            content()
        }
        .frame(maxWidth: .infinity)
    }

    private var logo: some View {
        let colors: [Color] = isAdmin ? [.rasOrange, Color(hex: "CC3300")] : [.rasGreen, .rasBlue]
        return Text(isAdmin ? "⚙" : "☢")
            .font(.ras(34))
            .foregroundStyle(isAdmin ? Color.rasAdminInk : Color.white)
            .frame(width: 76, height: 76)
            .background(Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
            .shadow(color: accent.opacity(0.35), radius: 12)
            .scaleEffect(holding ? 0.94 : 1)
            .animation(.easeInOut(duration: 0.3), value: holding)
            // The hidden door: hold the logo for three seconds.
            .onLongPressGesture(minimumDuration: 3, maximumDistance: 30, perform: {
                guard !isAdmin else { return }
                holding = false
                appState.loginError = nil
                router.go(.adminLogin)
            }, onPressingChanged: { pressing in
                if !isAdmin { holding = pressing }
            })
    }

    private func submit() {
        guard !isLoggingIn else { return }
        let name = username
        let pass = password
        Task { @MainActor in
            if isAdmin {
                if await adminState.login(username: name, password: pass) {
                    password = ""
                    router.go(.settings)
                }
            } else {
                if await appState.login(username: name, password: pass) {
                    password = ""
                    router.go(.mainMenu)
                }
            }
        }
    }
}
