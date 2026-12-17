import Foundation

// ==========================================================================
// The API both halves of the app talk to.
//
// It is the exact HTTP API of the Node server (server/index.js):
//
//   POST   /api/auth/login              app accounts
//   POST   /api/auth/admin-login        admin accounts
//   GET    /api/app/state               the ONE loaded session
//   GET    /api/admin/state             everything the control panel shows
//   PUT    /api/admin/sessions          create / update (also the autosave)
//   DELETE /api/admin/sessions/:id
//   PUT    /api/admin/config            { activeSessionId } / { lightTheme }
//   POST   /api/admin/users/:kind       kind = app | admin
//   PUT    /api/admin/users/:kind/:id   { username } / { password }
//   DELETE /api/admin/users/:kind/:id
//
// Two backends serve it:
//   * RemoteBackend — your deployed server, so the iPad shares the same
//     sessions and accounts as the web app.
//   * LocalBackend  — the same routes answered on the iPad itself, stored
//     in a JSON file in the app's Application Support folder. Used when no
//     server address is set, so the app works out of the box, offline.
// ==========================================================================

struct APIError: LocalizedError {
    let message: String
    let status: Int

    var errorDescription: String? { message }
}

protocol RASBackend {
    func send(method: String, path: String, body: Data?, token: String?) async throws -> Data
}

// Where the data lives. An empty server address means "on this iPad".
enum DataSource {
    private static let key = "ras.serverURL"

    static var serverURL: String {
        get { UserDefaults.standard.string(forKey: key) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: key) }
    }

    static var isLocal: Bool { serverURL.isEmpty }

    static var label: String { isLocal ? "On this iPad" : serverURL }

    // Accepts "ras.example.com", "https://ras.example.com/" or an IP with a
    // port, and returns a clean base URL — or nil when it is unusable.
    static func normalize(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "" }
        if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") {
            text = "https://" + text
        }
        while text.hasSuffix("/") { text.removeLast() }
        // Someone pasting the control URL from the browser: drop the hash route.
        if let hash = text.firstIndex(of: "#") {
            text = String(text[..<hash])
            while text.hasSuffix("/") { text.removeLast() }
        }
        guard let url = URL(string: text), url.host != nil else { return nil }
        return text
    }
}

// Thin wrapper over whichever backend is selected — the Swift twin of the
// web build's api/client.js.
final class APIClient {
    static let shared = APIClient()

    private var backend: RASBackend {
        DataSource.isLocal ? LocalBackend.shared : RemoteBackend(baseURL: DataSource.serverURL)
    }

    func request<T: Decodable>(_ type: T.Type, _ method: String, _ path: String,
                               json: [String: Any]? = nil, token: String? = nil) async throws -> T {
        let body = try json.map { try JSONSerialization.data(withJSONObject: $0) }
        return try await perform(type, method, path, body: body, token: token)
    }

    func request<T: Decodable, B: Encodable>(_ type: T.Type, _ method: String, _ path: String,
                                             encodable: B, token: String? = nil) async throws -> T {
        let body = try JSONEncoder().encode(encodable)
        return try await perform(type, method, path, body: body, token: token)
    }

    private func perform<T: Decodable>(_ type: T.Type, _ method: String, _ path: String,
                                       body: Data?, token: String?) async throws -> T {
        let data = try await backend.send(method: method, path: path, body: body, token: token)
        do {
            return try JSONDecoder().decode(T.self, from: data.isEmpty ? Data("{}".utf8) : data)
        } catch {
            throw APIError(message: "The server sent something unexpected.", status: 0)
        }
    }

    static func escape(_ component: String) -> String {
        component.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? component
    }
}

// ---- payloads ----------------------------------------------------------------

struct LoginResponse: Decodable {
    let token: String
    let username: String
    let role: String?
    let usingDefaultPassword: Bool?
}

struct AppStatePayload: Decodable {
    let activeSession: Session?
    let lightTheme: Bool
    let username: String?

    enum CodingKeys: String, CodingKey { case activeSession, lightTheme, username }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        activeSession = try? c.decodeIfPresent(Session.self, forKey: .activeSession)
        lightTheme = c.bool(.lightTheme)
        username = c.string(.username)
    }
}

struct AdminStatePayload: Decodable {
    let sessions: [Session]
    let activeSessionId: String?
    let lightTheme: Bool
    let appUsers: [AccountUser]
    let adminUsers: [AccountUser]
    let signedInAs: String?

    enum CodingKeys: String, CodingKey {
        case sessions, activeSessionId, lightTheme, appUsers, adminUsers, signedInAs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessions = c.list(Session.self, .sessions)
        activeSessionId = c.string(.activeSessionId)
        lightTheme = c.bool(.lightTheme)
        appUsers = c.list(AccountUser.self, .appUsers)
        adminUsers = c.list(AccountUser.self, .adminUsers)
        signedInAs = c.string(.signedInAs)
    }
}

struct ConfigPayload: Decodable {
    let lightTheme: Bool
    let activeSessionId: String?

    enum CodingKeys: String, CodingKey { case lightTheme, activeSessionId }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lightTheme = c.bool(.lightTheme)
        activeSessionId = c.string(.activeSessionId)
    }
}

// For { ok: true } and any other reply whose body we do not need.
struct EmptyResponse: Decodable {}
