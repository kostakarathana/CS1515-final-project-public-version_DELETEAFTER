import Foundation

struct OutboundRelayMessage: Encodable {
    let id: String
    let from: String
    let to: String
    let nonce: String
    let ciphertext: String
    let timestamp: String
}

final class RelayClient {
    private let baseURL: URL
    private let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    func send(_ message: OutboundRelayMessage) async throws {
        var request = URLRequest(url: baseURL.appendingPathComponent("messages"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(message)

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }

    func checkHealth() async throws -> Bool {
        var request = URLRequest(url: baseURL.appendingPathComponent("health"))
        request.httpMethod = "GET"
        request.timeoutInterval = 3

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return false
        }

        guard let body = try? JSONDecoder().decode(HealthResponse.self, from: data) else {
            return false
        }
        return body.status == "ok"
    }

    func fetchMessages(for recipient: String) async throws -> [ServerMessage] {
        var components = URLComponents(url: baseURL.appendingPathComponent("messages/\(recipient)"), resolvingAgainstBaseURL: false)
        components?.percentEncodedPath = "/messages/\(recipient.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? recipient)"
        guard let url = components?.url else {
            return []
        }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        return try JSONDecoder().decode([ServerMessage].self, from: data)
    }

    func fetchDebugMessages() async throws -> [ServerMessage] {
        let url = baseURL.appendingPathComponent("debug/messages")
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        return try JSONDecoder().decode([ServerMessage].self, from: data)
    }
}

private struct HealthResponse: Decodable {
    let status: String
}
