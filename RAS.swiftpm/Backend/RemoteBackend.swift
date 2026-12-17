import Foundation

// ==========================================================================
// Talks to the deployed Node server — the same one the web app uses — so
// the iPad and the browser share one set of sessions and accounts.
// ==========================================================================

struct RemoteBackend: RASBackend {
    let baseURL: String

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    func send(method: String, path: String, body: Data?, token: String?) async throws -> Data {
        guard let url = URL(string: baseURL + path) else {
            throw APIError(message: "The server address is not valid.", status: 0)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let result: (Data, URLResponse)
        do {
            result = try await RemoteBackend.session.data(for: request)
        } catch {
            throw APIError(message: "Cannot reach the server. Is the backend running?", status: 0)
        }
        let (data, response) = result

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let message = (object?["error"] as? String) ?? "Request failed (\(status))"
            throw APIError(message: message, status: status)
        }
        return data
    }
}
