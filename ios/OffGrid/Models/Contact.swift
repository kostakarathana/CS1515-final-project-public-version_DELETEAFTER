import Foundation

struct Contact: Identifiable, Codable {
    let id: UUID
    var name: String
    var relayID: String
    var pairingSeed: Data
    var createdAt: Date

    init(id: UUID = UUID(), name: String, relayID: String, pairingSeed: Data, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.relayID = relayID
        self.pairingSeed = pairingSeed
        self.createdAt = createdAt
    }

    init(name: String, pairingSeed: Data) {
        self.id = UUID()
        self.name = name
        self.relayID = name
        self.pairingSeed = pairingSeed
        self.createdAt = Date()
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case relayID
        case pairingSeed
        case createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        relayID = try container.decodeIfPresent(String.self, forKey: .relayID) ?? name
        pairingSeed = try container.decode(Data.self, forKey: .pairingSeed)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
}
