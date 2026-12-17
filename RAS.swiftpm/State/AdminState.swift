import Foundation

// ==========================================================================
// Control-panel state — the separate, password-protected half of the app.
//
// Everything Settings does lives here: sessions, which one is loaded,
// appearance, Data Input, and the two account lists. An app sign-in counts
// for nothing here; this needs an account from the admin list.
//
// Each mutation writes to the backend first, then folds the result back
// into local state so the screen updates without a full refetch.
// ==========================================================================

@MainActor
final class AdminState: ObservableObject {
    @Published private(set) var isSignedIn = false
    @Published private(set) var username: String?
    @Published private(set) var isLoggingIn = false
    @Published var loginError: String?

    @Published private(set) var sessions: [Session] = []
    @Published private(set) var activeSessionId: String?
    @Published private(set) var lightTheme = false
    @Published private(set) var appUsers: [AccountUser] = []
    @Published private(set) var adminUsers: [AccountUser] = []

    // Which session Data Input should open. nil means "new".
    @Published var editTargetId: String?

    private var token: String?
    private let api = APIClient.shared

    var activeSession: Session? {
        sessions.first { $0.id == activeSessionId }
    }

    var editTarget: Session? {
        guard let editTargetId else { return nil }
        return sessions.first { $0.id == editTargetId }
    }

    func users(_ kind: AccountKind) -> [AccountUser] {
        kind == .admin ? adminUsers : appUsers
    }

    private func apply(_ next: AdminStatePayload) {
        sessions = next.sessions
        activeSessionId = next.activeSessionId
        lightTheme = next.lightTheme
        appUsers = next.appUsers
        adminUsers = next.adminUsers
        if let name = next.signedInAs { username = name }
    }

    func refresh() async throws {
        do {
            let next = try await api.request(AdminStatePayload.self, "GET", "/api/admin/state", token: token)
            apply(next)
            isSignedIn = true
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
            let result = try await api.request(LoginResponse.self, "POST", "/api/auth/admin-login",
                                               json: ["username": name, "password": password])
            token = result.token
            username = result.username
            let next = try await api.request(AdminStatePayload.self, "GET", "/api/admin/state", token: token)
            apply(next)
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
        sessions = []
        activeSessionId = nil
        lightTheme = false
        appUsers = []
        adminUsers = []
        editTargetId = nil
    }

    // Runs a backend call; a 401 (expired or deleted account) signs out.
    private func guarded<T>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch let error as APIError where error.status == 401 {
            signOutLocally()
            throw error
        }
    }

    // ---- sessions ------------------------------------------------------------

    @discardableResult
    func saveSession(_ session: Session) async throws -> Session {
        let saved = try await guarded {
            try await api.request(Session.self, "PUT", "/api/admin/sessions", encodable: session, token: token)
        }
        if let idx = sessions.firstIndex(where: { $0.id == saved.id }) {
            sessions[idx] = saved
        } else {
            sessions.insert(saved, at: 0)
        }
        // Mirrors the server rule: the very first session saved becomes the
        // loaded one so a fresh install is not stuck on DEVICE NOT FOUND.
        if activeSessionId == nil { activeSessionId = saved.id }
        return saved
    }

    func deleteSession(_ id: String) async throws {
        _ = try await guarded {
            try await api.request(EmptyResponse.self, "DELETE",
                                  "/api/admin/sessions/\(APIClient.escape(id))", token: token)
        }
        sessions.removeAll { $0.id == id }
        if activeSessionId == id { activeSessionId = nil }
    }

    func setActiveSession(_ id: String?) async throws {
        let config = try await guarded {
            try await api.request(ConfigPayload.self, "PUT", "/api/admin/config",
                                  json: ["activeSessionId": id ?? NSNull()], token: token)
        }
        activeSessionId = config.activeSessionId
    }

    // Kept decorative on purpose — the original stored the preference but
    // never changed any colours, and the web build preserves that.
    func setLightTheme(_ value: Bool) async throws {
        let config = try await guarded {
            try await api.request(ConfigPayload.self, "PUT", "/api/admin/config",
                                  json: ["lightTheme": value], token: token)
        }
        lightTheme = config.lightTheme
    }

    // ---- accounts --------------------------------------------------------------

    func createUser(_ kind: AccountKind, username: String, password: String) async throws {
        let user = try await guarded {
            try await api.request(AccountUser.self, "POST", "/api/admin/users/\(kind.rawValue)",
                                  json: ["username": username, "password": password], token: token)
        }
        if kind == .admin { adminUsers.append(user) } else { appUsers.append(user) }
    }

    func updateUser(_ kind: AccountKind, id: String, username: String? = nil, password: String? = nil) async throws {
        var patch: [String: Any] = [:]
        if let username { patch["username"] = username }
        if let password { patch["password"] = password }
        let body = patch
        let renamingSelf = kind == .admin && username != nil
            && adminUsers.first(where: { $0.id == id })?.username == self.username
        let user = try await guarded {
            try await api.request(AccountUser.self, "PUT",
                                  "/api/admin/users/\(kind.rawValue)/\(APIClient.escape(id))",
                                  json: body, token: token)
        }
        if kind == .admin {
            adminUsers = adminUsers.map { $0.id == id ? user : $0 }
        } else {
            appUsers = appUsers.map { $0.id == id ? user : $0 }
        }
        // Renaming yourself keeps the "you" tag on the right row.
        if renamingSelf { self.username = user.username }
    }

    func deleteUser(_ kind: AccountKind, id: String) async throws {
        _ = try await guarded {
            try await api.request(EmptyResponse.self, "DELETE",
                                  "/api/admin/users/\(kind.rawValue)/\(APIClient.escape(id))", token: token)
        }
        if kind == .admin {
            adminUsers.removeAll { $0.id == id }
        } else {
            appUsers.removeAll { $0.id == id }
        }
    }
}
