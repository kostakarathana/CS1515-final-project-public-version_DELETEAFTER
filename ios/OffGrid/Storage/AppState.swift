import AVFoundation
import CryptoKit
import Foundation
import Network
import OffGridCrypto
import Security
#if canImport(UIKit)
import UIKit
#endif

struct SecurityCheck: Identifiable {
    enum Level {
        case ok
        case warning
        case critical
    }

    let id = UUID()
    let level: Level
    let title: String
    let detail: String
    let recommendation: String
}

struct SecurityAuditReport {
    let generatedAt: Date
    let checks: [SecurityCheck]

    var warnings: [SecurityCheck] {
        checks.filter { $0.level != .ok }
    }

    var criticalIssues: [SecurityCheck] {
        checks.filter { $0.level == .critical }
    }

    var hasWarnings: Bool {
        !warnings.isEmpty
    }

    var hasCriticalIssues: Bool {
        !criticalIssues.isEmpty
    }

    var summary: String {
        if hasCriticalIssues {
            return "\(criticalIssues.count) critical startup issue(s)"
        }
        if warnings.isEmpty {
            return "All startup checks passed"
        }
        return "\(warnings.count) startup warning(s)"
    }
}

struct TamperCheckResult: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let passed: Bool
}

@MainActor
final class AppState: ObservableObject {
    struct PairingPayload: Codable {
        let name: String
        let relayID: String?
        let seed: String
    }

    enum StatusLevel {
        case neutral
        case success
        case error
    }

    #if DEBUG
    enum SimulatorPairingRole {
        case alice
        case bob

        var localRelayID: String {
            switch self {
            case .alice:
                return "sim-alice"
            case .bob:
                return "sim-bob"
            }
        }

        var localName: String {
            switch self {
            case .alice:
                return "Alice"
            case .bob:
                return "Bob"
            }
        }

        var peerRelayID: String {
            switch self {
            case .alice:
                return SimulatorPairingRole.bob.localRelayID
            case .bob:
                return SimulatorPairingRole.alice.localRelayID
            }
        }

        var peerName: String {
            switch self {
            case .alice:
                return SimulatorPairingRole.bob.localName
            case .bob:
                return SimulatorPairingRole.alice.localName
            }
        }
    }
    #endif

    @Published var contacts: [Contact] = []
    @Published var selectedContactID: UUID?
    @Published var messagesByContact: [UUID: [ChatMessage]] = [:]
    @Published var statusText: String = "Idle"
    @Published var statusLevel: StatusLevel = .neutral
    @Published var relayURLText: String = "http://127.0.0.1:8001"
    @Published var securityAudit: SecurityAuditReport?
    @Published var isSecurityWarningPresented = false
    @Published var relayEvidenceMessages: [ServerMessage] = []
    @Published var tamperCheckResults: [TamperCheckResult] = []

    @Published private(set) var myID: String
    private var seenServerMessageIDs: Set<String> = []

    init() {
        self.myID = DeviceIdentityStore.loadOrCreateDeviceID()
        let storedContacts = ContactKeychainStore.load()
        self.contacts = storedContacts
        self.selectedContactID = storedContacts.first?.id
    }

    var selectedContact: Contact? {
        contacts.first(where: { $0.id == selectedContactID })
    }

    var myRelayID: String {
        myID
    }

    var selectedFingerprint: String {
        guard let seed = selectedContact?.pairingSeed else {
            return "---- ---- ---- ----"
        }

        return OffGridCrypto.pairingFingerprint(from: seed)
    }

    func addContact(name: String, pairingSeedBase64: String, relayID: String? = nil) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSeed = pairingSeedBase64.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRelayID = relayID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedRelayID = (trimmedRelayID?.isEmpty == false ? trimmedRelayID : trimmedName) ?? trimmedName

        guard !trimmedName.isEmpty else {
            statusText = "Name is required"
            statusLevel = .error
            return
        }
        guard let seed = Data(base64Encoded: trimmedSeed), seed.count == OffGridCrypto.pairingSeedByteCount else {
            statusText = "Seed must be valid base64 (32 bytes)"
            statusLevel = .error
            return
        }

        if let existing = contacts.first(where: { $0.relayID == resolvedRelayID && $0.pairingSeed == seed }) {
            selectedContactID = existing.id
            statusText = "Already paired with \(trimmedName)"
            statusLevel = .success
            return
        }
        if contacts.contains(where: { $0.relayID == resolvedRelayID && $0.pairingSeed != seed }) {
            statusText = "Relay ID already has a different seed"
            statusLevel = .error
            return
        }

        let contact = Contact(name: trimmedName, relayID: resolvedRelayID, pairingSeed: seed)
        contacts.append(contact)

        do {
            try ContactKeychainStore.save(contacts)
            selectedContactID = contact.id
            statusText = "Paired with \(trimmedName)"
            statusLevel = .success
        } catch {
            contacts.removeAll(where: { $0.id == contact.id })
            statusText = "Pairing save failed"
            statusLevel = .error
        }
    }

    func rememberGeneratedPairing(seedBase64: String) {
        let trimmedSeed = seedBase64.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let seed = Data(base64Encoded: trimmedSeed), seed.count == OffGridCrypto.pairingSeedByteCount else {
            statusText = "Seed must be valid base64 (32 bytes)"
            statusLevel = .error
            return
        }

        if let existing = contacts.first(where: { $0.pairingSeed == seed }) {
            selectedContactID = existing.id
            statusText = "Pairing seed already saved"
            statusLevel = .success
            return
        }

        let fingerprint = OffGridCrypto.pairingFingerprint(from: seed)
        let relayID = "pending:\(fingerprint.replacingOccurrences(of: " ", with: ""))"
        let contact = Contact(name: "Waiting for peer", relayID: relayID, pairingSeed: seed)
        contacts.append(contact)

        do {
            try ContactKeychainStore.save(contacts)
            selectedContactID = contact.id
            statusText = "Pairing seed saved locally"
            statusLevel = .success
        } catch {
            contacts.removeAll(where: { $0.id == contact.id })
            statusText = "Pairing save failed"
            statusLevel = .error
        }
    }

    func generateSeedBase64() -> String {
        OffGridCrypto.generatePairingSeed().base64EncodedString()
    }

    func makePairingPayload(name: String, seedBase64: String) -> String? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSeed = seedBase64.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedSeed.isEmpty else {
            return nil
        }
        guard let seed = Data(base64Encoded: trimmedSeed), seed.count == OffGridCrypto.pairingSeedByteCount else {
            return nil
        }

        let payload = PairingPayload(name: trimmedName, relayID: myID, seed: trimmedSeed)
        guard let data = try? JSONEncoder().encode(payload) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func applyScannedPayload(_ rawPayload: String) {
        if let data = rawPayload.data(using: .utf8),
           let payload = try? JSONDecoder().decode(PairingPayload.self, from: data) {
            addContact(name: payload.name, pairingSeedBase64: payload.seed, relayID: payload.relayID)
            return
        }

        statusText = "Invalid QR payload"
        statusLevel = .error
    }

    #if DEBUG
    func configureSimulatorPairing(as role: SimulatorPairingRole) {
        guard let seed = Data(base64Encoded: Self.simulatorPairingSeedBase64),
              seed.count == OffGridCrypto.pairingSeedByteCount else {
            statusText = "Simulator seed is invalid"
            statusLevel = .error
            return
        }

        myID = role.localRelayID
        DeviceIdentityStore.saveDeviceID(role.localRelayID)

        let contact = Contact(name: role.peerName, relayID: role.peerRelayID, pairingSeed: seed)
        contacts = [contact]
        selectedContactID = contact.id
        messagesByContact.removeAll()
        seenServerMessageIDs.removeAll()

        do {
            try ContactKeychainStore.save(contacts)
            statusText = "Simulator paired as \(role.localName) with \(role.peerName)"
            statusLevel = .success
        } catch {
            statusText = "Simulator pairing save failed"
            statusLevel = .error
        }
    }
    #endif

    func runStartupSecurityAudit() async {
        let audit = await SecurityAuditService().run(
            relayURLText: relayURLText,
            contacts: contacts,
            selectedContact: selectedContact
        )
        securityAudit = audit
        statusText = audit.summary
        statusLevel = audit.hasCriticalIssues ? .error : .success
        isSecurityWarningPresented = audit.hasCriticalIssues
    }

    func sendMessage(text: String) async {
        guard let contact = selectedContact else {
            statusText = "Select a contact first"
            statusLevel = .error
            return
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusText = "Message is empty"
            statusLevel = .error
            return
        }

        do {
            let key = OffGridCrypto.deriveMessageKey(from: contact.pairingSeed)
            let plaintext = Data(trimmed.utf8)
            let messageID = UUID().uuidString
            let senderID = myID
            let recipientID = contact.relayID
            guard !recipientID.hasPrefix("pending:") else {
                statusText = "Peer relay ID pending"
                statusLevel = .error
                return
            }
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let associatedData = OffGridCrypto.messageAssociatedData(
                id: messageID,
                sender: senderID,
                recipient: recipientID,
                timestamp: timestamp
            )
            let encrypted = try OffGridCrypto.encrypt(
                plaintext: plaintext,
                using: key,
                authenticating: associatedData
            )

            let outbound = OutboundRelayMessage(
                id: messageID,
                from: senderID,
                to: recipientID,
                nonce: encrypted.nonce.base64EncodedString(),
                ciphertext: encrypted.ciphertext.base64EncodedString(),
                timestamp: timestamp
            )

            let client = makeClient()
            try await client.send(outbound)

            let local = ChatMessage(text: trimmed, isFromMe: true)
            messagesByContact[contact.id, default: []].append(local)
            statusText = "Sent to relay"
            statusLevel = .success
        } catch {
            statusText = "Send failed: \(error.localizedDescription)"
            statusLevel = .error
        }
    }

    func refreshInbox() async {
        guard let contact = selectedContact else {
            statusText = "Select a contact first"
            statusLevel = .error
            return
        }

        do {
            let client = makeClient()
            let incoming = try await client.fetchMessages(for: myID)
            let key = OffGridCrypto.deriveMessageKey(from: contact.pairingSeed)

            var decryptedMessages: [ChatMessage] = []
            var learnedRelayID: String?
            var rejectedCount = 0
            for serverMessage in incoming {
                guard serverMessage.from != myID,
                      serverMessage.to == myID,
                      !seenServerMessageIDs.contains(serverMessage.id) else {
                    continue
                }
                guard let nonce = Data(base64Encoded: serverMessage.nonce),
                      let ciphertext = Data(base64Encoded: serverMessage.ciphertext) else {
                    rejectedCount += 1
                    continue
                }

                let associatedData = OffGridCrypto.messageAssociatedData(
                    id: serverMessage.id,
                    sender: serverMessage.from,
                    recipient: serverMessage.to,
                    timestamp: serverMessage.timestamp
                )
                if let plaintext = try? OffGridCrypto.decrypt(
                    ciphertext: ciphertext,
                    nonce: nonce,
                    using: key,
                    authenticating: associatedData
                ),
                   let text = String(data: plaintext, encoding: .utf8) {
                    decryptedMessages.append(ChatMessage(text: text, isFromMe: false))
                    seenServerMessageIDs.insert(serverMessage.id)
                    if contact.relayID != serverMessage.from {
                        learnedRelayID = serverMessage.from
                    }
                } else {
                    rejectedCount += 1
                }
            }

            if let learnedRelayID {
                updateRelayID(for: contact.id, relayID: learnedRelayID)
            }
            messagesByContact[contact.id, default: []].append(contentsOf: decryptedMessages)
            if rejectedCount > 0 {
                statusText = "Fetched \(decryptedMessages.count), rejected \(rejectedCount)"
                statusLevel = .error
            } else {
                statusText = "Fetched \(decryptedMessages.count) message(s)"
                statusLevel = .success
            }
        } catch {
            statusText = "Fetch failed: \(error.localizedDescription)"
            statusLevel = .error
        }
    }

    func loadRelayEvidence() async {
        do {
            let messages = try await makeClient().fetchDebugMessages()
            relayEvidenceMessages = messages
            statusText = "Relay exposes \(messages.count) ciphertext envelope(s)"
            statusLevel = .success
        } catch {
            statusText = "Relay evidence failed: \(error.localizedDescription)"
            statusLevel = .error
        }
    }

    func runLocalTamperChecks() {
        do {
            let seed = OffGridCrypto.generatePairingSeed()
            let key = OffGridCrypto.deriveMessageKey(from: seed)
            let plaintext = Data("local tamper check".utf8)
            let id = "tamper-check-message"
            let sender = "alice"
            let recipient = "bob"
            let timestamp = "2026-04-20T12:00:00Z"
            let associatedData = OffGridCrypto.messageAssociatedData(
                id: id,
                sender: sender,
                recipient: recipient,
                timestamp: timestamp
            )
            let encrypted = try OffGridCrypto.encrypt(
                plaintext: plaintext,
                using: key,
                authenticating: associatedData
            )

            var results: [TamperCheckResult] = []

            var tamperedCiphertext = encrypted.ciphertext
            tamperedCiphertext[0] ^= 0xFF
            results.append(tamperResult(
                title: "Ciphertext changed",
                rejected: rejects(ciphertext: tamperedCiphertext, nonce: encrypted.nonce, key: key, associatedData: associatedData),
                detail: "Flipping one ciphertext byte must fail AES-GCM authentication."
            ))

            var tamperedNonce = encrypted.nonce
            tamperedNonce[0] ^= 0xFF
            results.append(tamperResult(
                title: "Nonce changed",
                rejected: rejects(ciphertext: encrypted.ciphertext, nonce: tamperedNonce, key: key, associatedData: associatedData),
                detail: "Changing the 12-byte nonce must reject the sealed box."
            ))

            let alteredFields = [
                ("Message ID changed", OffGridCrypto.messageAssociatedData(id: "tamper-check-message-2", sender: sender, recipient: recipient, timestamp: timestamp)),
                ("Sender changed", OffGridCrypto.messageAssociatedData(id: id, sender: "mallory", recipient: recipient, timestamp: timestamp)),
                ("Recipient changed", OffGridCrypto.messageAssociatedData(id: id, sender: sender, recipient: "mallory", timestamp: timestamp)),
                ("Timestamp changed", OffGridCrypto.messageAssociatedData(id: id, sender: sender, recipient: recipient, timestamp: "2026-04-20T12:00:01Z"))
            ]

            for (title, tamperedAssociatedData) in alteredFields {
                results.append(tamperResult(
                    title: title,
                    rejected: rejects(
                        ciphertext: encrypted.ciphertext,
                        nonce: encrypted.nonce,
                        key: key,
                        associatedData: tamperedAssociatedData
                    ),
                    detail: "Changing authenticated envelope metadata must fail decryption."
                ))
            }

            tamperCheckResults = results
            statusText = results.allSatisfy(\.passed) ? "Tamper checks passed" : "Tamper checks failed"
            statusLevel = results.allSatisfy(\.passed) ? .success : .error
        } catch {
            tamperCheckResults = [
                TamperCheckResult(
                    title: "Tamper check setup failed",
                    detail: error.localizedDescription,
                    passed: false
                )
            ]
            statusText = "Tamper checks failed"
            statusLevel = .error
        }
    }

    private func makeClient() -> RelayClient {
        let trimmed = relayURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = URL(string: trimmed) ?? URL(string: "http://127.0.0.1:8001")!
        return RelayClient(baseURL: url)
    }

    #if DEBUG
    private static let simulatorPairingSeedBase64 = "AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA="
    #endif

    private func rejects(
        ciphertext: Data,
        nonce: Data,
        key: SymmetricKey,
        associatedData: Data
    ) -> Bool {
        (try? OffGridCrypto.decrypt(
            ciphertext: ciphertext,
            nonce: nonce,
            using: key,
            authenticating: associatedData
        )) == nil
    }

    private func tamperResult(title: String, rejected: Bool, detail: String) -> TamperCheckResult {
        TamperCheckResult(
            title: title,
            detail: rejected ? detail : "Unexpectedly decrypted after tampering.",
            passed: rejected
        )
    }

    private func updateRelayID(for contactID: UUID, relayID: String) {
        guard let index = contacts.firstIndex(where: { $0.id == contactID }) else {
            return
        }

        contacts[index].relayID = relayID
        if contacts[index].name.hasPrefix("pending ") || contacts[index].name == "Waiting for peer" {
            contacts[index].name = "peer \(relayID.prefix(8))"
        }
        try? ContactKeychainStore.save(contacts)
    }
}

private enum DeviceIdentityStore {
    private static let key = "edu.brown.offgrid.device-id.v1"

    static func loadOrCreateDeviceID() -> String {
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty {
            return existing
        }

        let created = UUID().uuidString
        UserDefaults.standard.set(created, forKey: key)
        return created
    }

    static func saveDeviceID(_ id: String) {
        UserDefaults.standard.set(id, forKey: key)
    }
}

private enum ContactKeychainStore {
    private static let service = "edu.brown.offgrid"
    private static let account = "contacts.v1"

    static func load() -> [Contact] {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return []
        }

        return (try? JSONDecoder().decode([Contact].self, from: data)) ?? []
    }

    static func save(_ contacts: [Contact]) throws {
        let data = try JSONEncoder().encode(contacts)
        let query = baseQuery()
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        guard updateStatus == errSecItemNotFound else {
            throw KeychainStoreError.saveFailed(updateStatus)
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainStoreError.saveFailed(addStatus)
        }
    }

    private static func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

private enum KeychainStoreError: Error {
    case saveFailed(OSStatus)
}

private final class SecurityAuditService {
    func run(
        relayURLText: String,
        contacts: [Contact],
        selectedContact: Contact?
    ) async -> SecurityAuditReport {
        async let networkChecks = checkNetworkPath()
        async let relayChecks = checkRelay(relayURLText: relayURLText)

        var checks: [SecurityCheck] = []
        checks.append(contentsOf: await networkChecks)
        checks.append(contentsOf: await relayChecks)
        checks.append(contentsOf: checkCameraPermission())
        checks.append(contentsOf: checkProtectedData())
        checks.append(contentsOf: checkPairingState(contacts: contacts, selectedContact: selectedContact))
        checks.append(checkPeerPresenceLimit())

        return SecurityAuditReport(generatedAt: Date(), checks: checks)
    }

    private func checkNetworkPath() async -> [SecurityCheck] {
        let path = await currentNetworkPath()
        var checks: [SecurityCheck] = []

        switch path.status {
        case .satisfied:
            checks.append(SecurityCheck(
                level: .ok,
                title: "Network path available",
                detail: "The device has an active network path for relay traffic.",
                recommendation: "Messages can be sent once the relay is reachable."
            ))
        case .requiresConnection:
            checks.append(SecurityCheck(
                level: .warning,
                title: "Network requires connection",
                detail: "iOS reports that the network path exists but is not currently active.",
                recommendation: "Open Wi-Fi or cellular settings before relying on relay delivery."
            ))
        case .unsatisfied:
            checks.append(SecurityCheck(
                level: .critical,
                title: "Network unavailable",
                detail: "iOS reports no usable network path.",
                recommendation: "Connect to Wi-Fi or cellular before sending or receiving relay messages."
            ))
        @unknown default:
            checks.append(SecurityCheck(
                level: .warning,
                title: "Unknown network status",
                detail: "iOS returned a network path state this app does not recognize.",
                recommendation: "Treat relay connectivity as unverified until a message round trip succeeds."
            ))
        }

        if path.usesInterfaceType(.wifi) {
            checks.append(SecurityCheck(
                level: .ok,
                title: "Wi-Fi interface active",
                detail: "Current traffic can use Wi-Fi.",
                recommendation: "Keep both clients on the expected local network."
            ))
        } else if path.usesInterfaceType(.cellular) {
            checks.append(SecurityCheck(
                level: .warning,
                title: "Using cellular path",
                detail: "The current route appears to use cellular data instead of Wi-Fi.",
                recommendation: "Use the intended Wi-Fi network, or switch the relay URL to a reachable HTTPS endpoint."
            ))
        } else if path.usesInterfaceType(.wiredEthernet) {
            checks.append(SecurityCheck(
                level: .ok,
                title: "Wired interface active",
                detail: "Current traffic can use wired Ethernet.",
                recommendation: "Confirm the relay host is reachable from this network segment."
            ))
        } else {
            checks.append(SecurityCheck(
                level: .warning,
                title: "Wi-Fi not confirmed",
                detail: "The active path is not reporting Wi-Fi.",
                recommendation: "For local relays, confirm the device is on the expected Wi-Fi network."
            ))
        }

        if path.isConstrained {
            checks.append(SecurityCheck(
                level: .warning,
                title: "Low Data Mode active",
                detail: "iOS marks this path as constrained.",
                recommendation: "Delivery may be delayed or restricted. Disable Low Data Mode for this network if needed."
            ))
        }

        if path.isExpensive {
            checks.append(SecurityCheck(
                level: .warning,
                title: "Expensive network path",
                detail: "iOS marks this path as expensive, commonly cellular or hotspot traffic.",
                recommendation: "Avoid accidental metered relay traffic."
            ))
        }

        return checks
    }

    private func currentNetworkPath() async -> NWPath {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            let queue = DispatchQueue(label: "offgrid.security.path")
            var didResume = false

            func resume(with path: NWPath) {
                guard !didResume else { return }
                didResume = true
                monitor.cancel()
                continuation.resume(returning: path)
            }

            monitor.pathUpdateHandler = { path in
                queue.async {
                    resume(with: path)
                }
            }
            monitor.start(queue: queue)

            queue.asyncAfter(deadline: .now() + 1.5) {
                resume(with: monitor.currentPath)
            }
        }
    }

    private func checkRelay(relayURLText: String) async -> [SecurityCheck] {
        let trimmed = relayURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else {
            return [
                SecurityCheck(
                    level: .critical,
                    title: "Relay URL invalid",
                    detail: "The configured relay URL cannot be parsed.",
                    recommendation: "Use a URL such as http://127.0.0.1:8001 for local relays or https://example.com for remote relays."
                )
            ]
        }

        var checks: [SecurityCheck] = []
        let host = url.host ?? ""
        let localHost = isLocalRelayHost(host)

        if scheme == "https" {
            checks.append(SecurityCheck(
                level: .ok,
                title: "Relay transport uses HTTPS",
                detail: "The relay URL uses HTTPS. Message confidentiality still comes from local AEAD encryption.",
                recommendation: "Keep HTTPS for non-local relays."
            ))
        } else if scheme == "http", localHost {
            checks.append(SecurityCheck(
                level: .warning,
                title: "Local HTTP relay",
                detail: "The relay URL uses HTTP, but the host is local.",
                recommendation: "Use HTTPS for any relay outside localhost or a controlled lab network."
            ))
        } else {
            checks.append(SecurityCheck(
                level: .critical,
                title: "Unsafe relay transport",
                detail: "The relay URL is not HTTPS and is not a recognized local host.",
                recommendation: "Switch the relay URL to HTTPS or a local development address."
            ))
        }

        do {
            let healthy = try await RelayClient(baseURL: url).checkHealth()
            checks.append(SecurityCheck(
                level: healthy ? .ok : .warning,
                title: healthy ? "Relay health check passed" : "Relay health check failed",
                detail: healthy ? "GET /health returned status ok." : "The relay responded but did not return the expected health body.",
                recommendation: healthy ? "Relay transport is available." : "Confirm the relay server is running the expected OffGrid API."
            ))
        } catch {
            checks.append(SecurityCheck(
                level: .warning,
                title: "Relay unreachable",
                detail: "GET /health failed: \(error.localizedDescription)",
                recommendation: "Start the FastAPI relay or update the relay URL before sending messages."
            ))
        }

        return checks
    }

    private func isLocalRelayHost(_ host: String) -> Bool {
        let lowercased = host.lowercased()
        return lowercased == "localhost"
            || lowercased == "127.0.0.1"
            || lowercased == "::1"
            || lowercased.hasSuffix(".local")
            || lowercased.hasPrefix("192.168.")
            || lowercased.hasPrefix("10.")
            || lowercased.range(of: #"^172\.(1[6-9]|2[0-9]|3[0-1])\."#, options: .regularExpression) != nil
    }

    private func checkCameraPermission() -> [SecurityCheck] {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return [
                SecurityCheck(
                    level: .ok,
                    title: "Camera permission granted",
                    detail: "QR scanning can open the camera.",
                    recommendation: "Use camera scanning only for in-person pairing."
                )
            ]
        case .notDetermined:
            return [
                SecurityCheck(
                    level: .warning,
                    title: "Camera permission not requested",
                    detail: "QR scanning will prompt for camera access the first time it opens.",
                    recommendation: "Grant camera access only when you are ready to scan an in-person pairing QR."
                )
            ]
        case .denied, .restricted:
            return [
                SecurityCheck(
                    level: .critical,
                    title: "Camera permission unavailable",
                    detail: "QR scanning cannot work while camera access is denied or restricted.",
                    recommendation: "Enable camera access in Settings before pairing via QR code."
                )
            ]
        @unknown default:
            return [
                SecurityCheck(
                    level: .warning,
                    title: "Unknown camera permission",
                    detail: "iOS returned a camera permission state this app does not recognize.",
                    recommendation: "Open QR scanner once and confirm camera access before pairing."
                )
            ]
        }
    }

    private func checkProtectedData() -> [SecurityCheck] {
        #if canImport(UIKit)
        if UIApplication.shared.isProtectedDataAvailable {
            return [
                SecurityCheck(
                    level: .ok,
                    title: "Protected data available",
                    detail: "iOS reports protected app data is available while the device is unlocked.",
                    recommendation: "Keep the device locked when not actively using OffGrid."
                )
            ]
        }
        return [
            SecurityCheck(
                level: .critical,
                title: "Protected data unavailable",
                detail: "iOS reports protected app data is currently unavailable.",
                recommendation: "Unlock the device before accessing pairing material or messages."
            )
        ]
        #else
        return []
        #endif
    }

    private func checkPairingState(contacts: [Contact], selectedContact: Contact?) -> [SecurityCheck] {
        if contacts.isEmpty {
            return [
                SecurityCheck(
                    level: .warning,
                    title: "No paired contacts",
                    detail: "No in-person QR pairing has been added on this device.",
                    recommendation: "Pair with another device before expecting send/receive to work."
                )
            ]
        }

        if selectedContact == nil {
            return [
                SecurityCheck(
                    level: .warning,
                    title: "No active peer selected",
                    detail: "Contacts exist, but none is selected for chat.",
                    recommendation: "Select a paired contact before sending or fetching messages."
                )
            ]
        }

        return [
            SecurityCheck(
                level: .ok,
                title: "Paired contact selected",
                detail: "A local pairing record is selected for encryption and decryption.",
                recommendation: "This confirms local pairing state only, not live peer presence."
            )
        ]
    }

    private func checkPeerPresenceLimit() -> SecurityCheck {
        SecurityCheck(
            level: .warning,
            title: "Peer presence not verifiable",
            detail: "The relay is a mailbox and does not support live peer sessions, authenticated presence, or device-online checks.",
            recommendation: "Treat a selected contact as local pairing state only. Confirm the other device manually until a presence protocol is added."
        )
    }
}
