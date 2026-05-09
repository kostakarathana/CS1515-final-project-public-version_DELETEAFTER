import Foundation

struct ChatMessage: Identifiable {
    let id: UUID
    let text: String
    let isFromMe: Bool
    let timestamp: Date

    init(text: String, isFromMe: Bool, timestamp: Date = Date()) {
        self.id = UUID()
        self.text = text
        self.isFromMe = isFromMe
        self.timestamp = timestamp
    }
}

/// Relay envelope returned by the server.
struct ServerMessage: Codable {
    let id: String
    let from: String
    let to: String
    let nonce: String
    let ciphertext: String
    let timestamp: String
}
