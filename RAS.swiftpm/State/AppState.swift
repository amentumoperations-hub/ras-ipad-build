import Foundation

// ==========================================================================
// App-side state — the main menu and the simulation, nothing else.
//
// Deliberately read-only: it can sign in, and it can read the ONE session
// the admin marked as loaded. It cannot create, edit, delete or choose
// sessions — all of that lives in the control panel (AdminState).
// ==========================================================================

@MainActor
final class AppState: ObservableObject {
    @Published private(set) var isSignedIn = false
    @Published private(set) var username: String?
    @Published private(set) var isLoggingIn = false
    @Published var loginError: String?
    @Published private(set) var activeSession: Session?
    @Published private(set) var lightTheme = false

    private var token: String?
    private let api = APIClient.shared

    var activeSessionName: String? { activeSession?.label }

    private func apply(_ data: AppStatePayload) {
        activeSession = data.activeSession
        lightTheme = data.lightTheme
        if let name = data.username { username = name }
    }

    // Pulls the currently loaded session. Called on sign-in, and again every
    // time START is pressed so an admin swapping the loaded device takes
    // effect without anyone signing out and back in.
    @discardableResult
    func refresh() async throws -> AppStatePayload {
        do {
            let data = try await api.request(AppStatePayload.self, "GET", "/api/app/state", token: token)
            apply(data)
            isSignedIn = true
            return data
        } catch let error as APIError where error.status == 401 {
            signOutLocally()
            throw error
        }
    }

    func login(username rawUsername: String, password: String) async -> Bool {
        let name = rawUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else {
            loginError = "Enter your username and password to continue."
            return false
        }
        isLoggingIn = true
        loginError = nil
        defer { isLoggingIn = false }
        do {
            let result = try await api.request(LoginResponse.self, "POST", "/api/auth/login",
                                               json: ["username": name, "password": password])
            token = result.token
            username = result.username
            let data = try await api.request(AppStatePayload.self, "GET", "/api/app/state", token: token)
            apply(data)
            isSignedIn = true
            return true
        } catch {
            loginError = error.localizedDescription
            token = nil
            return false
        }
    }

    func logout() {
        signOutLocally()
        loginError = nil
    }

    private func signOutLocally() {
        token = nil
        isSignedIn = false
        username = nil
        activeSession = nil
    }
}
