import SwiftUI

// ==========================================================================
// App root — two separate halves in one app, the same split as the web.
//
//   App sign-in  ->  Main menu  ->  Simulation          (app accounts)
//   Control-panel sign-in  ->  Settings  <->  Data Input (admin accounts)
//
// There is no visible link from the app half to the control half. The web
// build hides it behind an unlisted URL (/#/control-9271); on the iPad the
// door is a hidden gesture instead: press and hold the ☢ logo on the app
// sign-in screen for three seconds. Signing into one half never signs you
// into the other — they hold separate tokens.
// ==========================================================================

@main
struct RASApp: App {
    @StateObject private var router = Router()
    @StateObject private var appState = AppState()
    @StateObject private var adminState = AdminState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(router)
                .environmentObject(appState)
                .environmentObject(adminState)
                .preferredColorScheme(.dark)
                .tint(.rasGreen)
        }
    }
}

enum Route: Equatable {
    case appLogin
    case mainMenu
    case simulation
    case adminLogin
    case settings
    case input
}

@MainActor
final class Router: ObservableObject {
    @Published var route: Route = .appLogin

    func go(_ next: Route) {
        withAnimation(.easeInOut(duration: 0.25)) {
            route = next
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var adminState: AdminState

    var body: some View {
        ZStack {
            Color.rasBg.ignoresSafeArea()
            screen
                .transition(.opacity)
        }
    }

    // Guards: the app screens need an app sign-in, the control-panel
    // screens need an admin sign-in. Anything else lands on that half's
    // sign-in screen.
    @ViewBuilder
    private var screen: some View {
        switch router.route {
        case .appLogin:
            LoginView(variant: .app)
        case .mainMenu:
            if appState.isSignedIn { MainMenuView() } else { LoginView(variant: .app) }
        case .simulation:
            if appState.isSignedIn { SimulationView() } else { LoginView(variant: .app) }
        case .adminLogin:
            LoginView(variant: .admin)
        case .settings:
            if adminState.isSignedIn { SettingsView() } else { LoginView(variant: .admin) }
        case .input:
            if adminState.isSignedIn { InputView() } else { LoginView(variant: .admin) }
        }
    }
}
