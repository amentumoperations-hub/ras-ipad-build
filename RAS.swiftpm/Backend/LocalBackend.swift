import Foundation
import CommonCrypto
import Security

// ==========================================================================
// The Node server's routes, answered on the iPad itself.
//
// Same rules as server/index.js + server/store.js — one shared dataset,
// two account lists, the first saved session becomes the loaded device,
// the only admin account cannot be deleted, ten failed sign-ins in a
// minute triggers a cool-off — stored in one JSON file:
//
//     Application Support/RAS/store.json
//
// Passwords are PBKDF2-SHA256 with a per-account salt. Sign-in tokens live
// in memory only, so quitting the app signs everyone out (the web build
// keeps them in sessionStorage, which behaves the same way per tab).
//
// On a fresh install it creates the same starter accounts as the server:
//     admin / radiation      (control panel)
//     operator / operator    (app)
// flagged STARTER PASSWORD in the control panel until they are changed.
// ==========================================================================

private struct StoredUser: Codable {
    var id: String
    var username: String
    var salt: String
    var hash: String
    var isDefault: Bool
    var createdAt: String

    var publicUser: AccountUser {
        AccountUser(id: id, username: username, isDefault: isDefault, createdAt: createdAt)
    }
}

private struct LocalConfig: Codable {
    var lightTheme = false
    var activeSessionId: String?
}

private struct LocalStore: Codable {
    var version = 2
    var config = LocalConfig()
    var sessions: [Session] = []
    var appUsers: [StoredUser] = []
    var adminUsers: [StoredUser] = []
}

private struct Claims {
    let username: String
    let role: String
    let expires: Date
}

actor LocalBackend: RASBackend {
    static let shared = LocalBackend()

    private static let defaultAdmin = (username: "admin", password: "radiation")
    private static let defaultAppUser = (username: "operator", password: "operator")
    private static let tokenTTL: TimeInterval = 60 * 60 * 12
    private static let failWindow: TimeInterval = 60
    private static let failLimit = 10

    private var store: LocalStore?
    private var tokens: [String: Claims] = [:]
    private var failures: (first: Date, count: Int)?

    // ---- entry point ---------------------------------------------------------

    func send(method: String, path: String, body: Data?, token: String?) async throws -> Data {
        var data = try loadStore()
        let parts = path.split(separator: "/").map { $0.removingPercentEncoding ?? String($0) }
        let json = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]

        guard parts.count >= 3, parts[0] == "api" else { throw notFound }

        switch (parts[1], parts[2]) {
        case ("auth", "login") where method == "POST":
            return try login(json, role: "app", data)
        case ("auth", "admin-login") where method == "POST":
            return try login(json, role: "admin", data)

        case ("app", "state") where method == "GET":
            let claims = try authenticate(token, adminOnly: false, data)
            let active = data.sessions.first { $0.id == data.config.activeSessionId }
            return try encode(AppStateOut(activeSession: active, lightTheme: data.config.lightTheme,
                                          username: claims.username))

        case ("admin", "state") where method == "GET":
            let claims = try authenticate(token, adminOnly: true, data)
            return try encode(AdminStateOut(
                sessions: data.sessions,
                activeSessionId: data.config.activeSessionId,
                lightTheme: data.config.lightTheme,
                appUsers: data.appUsers.map(\.publicUser),
                adminUsers: data.adminUsers.map(\.publicUser),
                signedInAs: claims.username))

        case ("admin", "sessions"):
            _ = try authenticate(token, adminOnly: true, data)
            if method == "PUT", parts.count == 3 {
                guard let body, let incoming = try? JSONDecoder().decode(Session.self, from: body) else {
                    throw APIError(message: "That session could not be read.", status: 400)
                }
                let session = incoming.normalized()
                if let idx = data.sessions.firstIndex(where: { $0.id == session.id }) {
                    data.sessions[idx] = session
                } else {
                    data.sessions.insert(session, at: 0)
                }
                // First session ever saved becomes the loaded device, so a
                // fresh install is not stuck on "DEVICE NOT FOUND".
                if data.config.activeSessionId == nil { data.config.activeSessionId = session.id }
                try save(data)
                return try encode(session)
            }
            if method == "DELETE", parts.count == 4 {
                let id = parts[3]
                data.sessions.removeAll { $0.id == id }
                if data.config.activeSessionId == id { data.config.activeSessionId = nil }
                try save(data)
                return try object(["ok": true])
            }
            throw notFound

        case ("admin", "config") where method == "PUT":
            _ = try authenticate(token, adminOnly: true, data)
            if json.keys.contains("lightTheme") {
                data.config.lightTheme = (json["lightTheme"] as? Bool) ?? false
            }
            if json.keys.contains("activeSessionId") {
                let id = json["activeSessionId"] as? String
                data.config.activeSessionId = data.sessions.contains { $0.id == id } ? id : nil
            }
            try save(data)
            return try encode(data.config)

        case ("admin", "users"):
            _ = try authenticate(token, adminOnly: true, data)
            guard parts.count >= 4, let kind = AccountKind(rawValue: parts[3]) else {
                throw APIError(message: "Unknown account type", status: 400)
            }
            if method == "POST", parts.count == 4 {
                return try createUser(kind, json, &data)
            }
            if method == "PUT", parts.count == 5 {
                return try updateUser(kind, id: parts[4], json, &data)
            }
            if method == "DELETE", parts.count == 5 {
                return try deleteUser(kind, id: parts[4], &data)
            }
            throw notFound

        default:
            throw notFound
        }
    }

    // ---- auth ------------------------------------------------------------------

    private var notFound: APIError { APIError(message: "Not found", status: 404) }

    private func login(_ json: [String: Any], role: String, _ data: LocalStore) throws -> Data {
        if let entry = failures {
            if Date().timeIntervalSince(entry.first) > LocalBackend.failWindow {
                failures = nil
            } else if entry.count >= LocalBackend.failLimit {
                throw APIError(message: "Too many failed attempts. Wait a minute and try again.", status: 429)
            }
        }

        let username = normalizeUsername(json["username"] as? String)
        let password = (json["password"] as? String) ?? ""
        guard !username.isEmpty, !password.isEmpty else {
            throw APIError(message: "Username and password are both required.", status: 400)
        }

        let list = role == "admin" ? data.adminUsers : data.appUsers
        guard let user = list.first(where: { $0.username == username }),
              Self.verify(password, salt: user.salt, hash: user.hash) else {
            noteFailure()
            throw APIError(message: "Incorrect username or password.", status: 401)
        }

        failures = nil
        let token = Self.randomHex(32)
        tokens[token] = Claims(username: user.username, role: role,
                               expires: Date().addingTimeInterval(LocalBackend.tokenTTL))
        return try object([
            "token": token,
            "username": user.username,
            "role": role,
            "usingDefaultPassword": user.isDefault,
        ])
    }

    private func noteFailure() {
        if let entry = failures, Date().timeIntervalSince(entry.first) <= LocalBackend.failWindow {
            failures = (entry.first, entry.count + 1)
        } else {
            failures = (Date(), 1)
        }
    }

    // Admins may also open the app itself, so app routes accept either role.
    @discardableResult
    private func authenticate(_ token: String?, adminOnly: Bool, _ data: LocalStore) throws -> Claims {
        let denied = APIError(message: adminOnly ? "Admin sign-in required" : "Sign in required", status: 401)
        guard let token, let claims = tokens[token] else { throw denied }
        guard claims.expires > Date() else {
            tokens[token] = nil
            throw denied
        }
        // The account has to still exist — deleting a user takes effect on
        // their next request.
        let list = claims.role == "admin" ? data.adminUsers : data.appUsers
        guard list.contains(where: { $0.username == claims.username }) else { throw denied }
        if adminOnly && claims.role != "admin" { throw denied }
        return claims
    }

    // ---- accounts --------------------------------------------------------------

    private func createUser(_ kind: AccountKind, _ json: [String: Any], _ data: inout LocalStore) throws -> Data {
        let username = normalizeUsername(json["username"] as? String)
        let password = (json["password"] as? String) ?? ""
        guard !username.isEmpty else { throw APIError(message: "Username is required.", status: 400) }
        guard password.count >= 4 else {
            throw APIError(message: "Password must be at least 4 characters.", status: 400)
        }
        let list = kind == .admin ? data.adminUsers : data.appUsers
        guard !list.contains(where: { $0.username == username }) else {
            throw APIError(message: "\"\(username)\" already exists.", status: 409)
        }
        let user = Self.makeUser(username, password, isDefault: false)
        if kind == .admin { data.adminUsers.append(user) } else { data.appUsers.append(user) }
        try save(data)
        return try encode(user.publicUser)
    }

    private func updateUser(_ kind: AccountKind, id: String, _ json: [String: Any],
                            _ data: inout LocalStore) throws -> Data {
        let nextUsername: String? = json.keys.contains("username")
            ? normalizeUsername(json["username"] as? String) : nil
        let nextPassword: String? = json.keys.contains("password")
            ? ((json["password"] as? String) ?? "") : nil

        if let nextUsername, nextUsername.isEmpty {
            throw APIError(message: "Username cannot be empty.", status: 400)
        }
        if let nextPassword, nextPassword.count < 4 {
            throw APIError(message: "Password must be at least 4 characters.", status: 400)
        }

        var list = kind == .admin ? data.adminUsers : data.appUsers
        guard let idx = list.firstIndex(where: { $0.id == id }) else {
            throw APIError(message: "That account no longer exists.", status: 409)
        }
        if let nextUsername, nextUsername != list[idx].username {
            guard !list.contains(where: { $0.username == nextUsername }) else {
                throw APIError(message: "\"\(nextUsername)\" already exists.", status: 409)
            }
            // Keep anyone signed in under the old name signed in.
            for (key, claims) in tokens where claims.username == list[idx].username && claims.role == kind.rawValue {
                tokens[key] = Claims(username: nextUsername, role: claims.role, expires: claims.expires)
            }
            list[idx].username = nextUsername
        }
        if let nextPassword, !nextPassword.isEmpty {
            let salt = Self.randomHex(16)
            list[idx].salt = salt
            list[idx].hash = Self.derive(nextPassword, salt: salt)
            list[idx].isDefault = false // no longer a starter password
        }
        if kind == .admin { data.adminUsers = list } else { data.appUsers = list }
        try save(data)
        return try encode(list[idx].publicUser)
    }

    private func deleteUser(_ kind: AccountKind, id: String, _ data: inout LocalStore) throws -> Data {
        let list = kind == .admin ? data.adminUsers : data.appUsers
        guard list.contains(where: { $0.id == id }) else {
            throw APIError(message: "That account no longer exists.", status: 409)
        }
        // Removing the last admin would lock the control panel forever.
        if kind == .admin && list.count == 1 {
            throw APIError(message: "You cannot delete the only admin account.", status: 409)
        }
        if kind == .admin {
            data.adminUsers.removeAll { $0.id == id }
        } else {
            data.appUsers.removeAll { $0.id == id }
        }
        try save(data)
        return try object(["ok": true])
    }

    private func normalizeUsername(_ raw: String?) -> String {
        (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // ---- disk --------------------------------------------------------------------

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("RAS", isDirectory: true).appendingPathComponent("store.json")
    }

    private func loadStore() throws -> LocalStore {
        if let store { return store }
        var loaded: LocalStore
        var dirty = false
        if let raw = try? Data(contentsOf: Self.fileURL),
           let decoded = try? JSONDecoder().decode(LocalStore.self, from: raw) {
            loaded = decoded
        } else {
            loaded = LocalStore()
            dirty = true
        }
        if loaded.appUsers.isEmpty {
            loaded.appUsers = [Self.makeUser(Self.defaultAppUser.username, Self.defaultAppUser.password, isDefault: true)]
            dirty = true
        }
        if loaded.adminUsers.isEmpty {
            loaded.adminUsers = [Self.makeUser(Self.defaultAdmin.username, Self.defaultAdmin.password, isDefault: true)]
            dirty = true
        }
        // An active id pointing at a deleted session is the same as none.
        if let id = loaded.config.activeSessionId, !loaded.sessions.contains(where: { $0.id == id }) {
            loaded.config.activeSessionId = nil
            dirty = true
        }
        if dirty { try save(loaded) } else { store = loaded }
        return loaded
    }

    // Writes atomically (temp file + rename), so a crash mid-write cannot
    // leave a half-written store behind.
    private func save(_ next: LocalStore) throws {
        do {
            let url = Self.fileURL
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(next).write(to: url, options: .atomic)
            store = next
        } catch {
            throw APIError(message: "Could not save on this iPad: \(error.localizedDescription)", status: 500)
        }
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        try JSONEncoder().encode(value)
    }

    private func object(_ dict: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: dict)
    }

    // ---- crypto ----------------------------------------------------------------

    private static func makeUser(_ username: String, _ password: String, isDefault: Bool) -> StoredUser {
        let salt = randomHex(16)
        return StoredUser(id: newID(), username: username, salt: salt, hash: derive(password, salt: salt),
                          isDefault: isDefault, createdAt: isoNow())
    }

    private static func randomHex(_ bytes: Int) -> String {
        var buffer = [UInt8](repeating: 0, count: bytes)
        if SecRandomCopyBytes(kSecRandomDefault, bytes, &buffer) != errSecSuccess {
            buffer = (0..<bytes).map { _ in UInt8.random(in: 0...255) }
        }
        return buffer.map { String(format: "%02x", $0) }.joined()
    }

    private static func derive(_ password: String, salt: String) -> String {
        let passwordBytes = Array(password.utf8).map { CChar(bitPattern: $0) }
        let saltBytes = Array(salt.utf8)
        let length = 32
        var derived = [UInt8](repeating: 0, count: length)
        let status = CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            passwordBytes, passwordBytes.count,
            saltBytes, saltBytes.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
            100_000,
            &derived, length
        )
        guard Int(status) == Int(kCCSuccess) else { return "" }
        return derived.map { String(format: "%02x", $0) }.joined()
    }

    private static func verify(_ password: String, salt: String, hash: String) -> Bool {
        guard !salt.isEmpty, !hash.isEmpty else { return false }
        let candidate = Array(derive(password, salt: salt).utf8)
        let expected = Array(hash.utf8)
        guard candidate.count == expected.count else { return false }
        // Constant-time compare.
        var diff: UInt8 = 0
        for i in 0..<candidate.count { diff |= candidate[i] ^ expected[i] }
        return diff == 0
    }
}

// ---- response shapes -------------------------------------------------------------

private struct AppStateOut: Encodable {
    let activeSession: Session?
    let lightTheme: Bool
    let username: String
}

private struct AdminStateOut: Encodable {
    let sessions: [Session]
    let activeSessionId: String?
    let lightTheme: Bool
    let appUsers: [AccountUser]
    let adminUsers: [AccountUser]
    let signedInAs: String
}
