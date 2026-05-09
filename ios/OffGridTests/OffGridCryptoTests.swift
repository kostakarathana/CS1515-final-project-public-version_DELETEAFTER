
import CryptoKit
import Foundation
import XCTest
@testable import OffGridCrypto

final class OffGridCryptoTests: XCTestCase {

    // MARK: - Pairing Seed

    func testPairingSeedIs32Bytes() {
        let seed = OffGridCrypto.generatePairingSeed()
        XCTAssertEqual(seed.count, 32)
    }

    func testPairingSeedsAreUnique() {
        let seed1 = OffGridCrypto.generatePairingSeed()
        let seed2 = OffGridCrypto.generatePairingSeed()
        XCTAssertNotEqual(seed1, seed2)
    }

    func testPairingFingerprintDoesNotExposeSeedPrefix() {
        let seed = Data((0..<32).map(UInt8.init))
        let rawPrefix = seed.prefix(8).map { String(format: "%02X", $0) }.joined()
        let fingerprint = OffGridCrypto.pairingFingerprint(from: seed)

        XCTAssertFalse(fingerprint.replacingOccurrences(of: " ", with: "").hasPrefix(rawPrefix))
        XCTAssertEqual(fingerprint.count, 19)
    }

    // MARK: - Key Derivation

    func testDeriveMessageKeyIsDeterministic() {
        let seed = OffGridCrypto.generatePairingSeed()
        let key1 = OffGridCrypto.deriveMessageKey(from: seed)
        let key2 = OffGridCrypto.deriveMessageKey(from: seed)
        // Same seed → same key
        XCTAssertEqual(
            key1.withUnsafeBytes { Data($0) },
            key2.withUnsafeBytes { Data($0) }
        )
    }

    func testDifferentSeedsProduceDifferentKeys() {
        let seed1 = OffGridCrypto.generatePairingSeed()
        let seed2 = OffGridCrypto.generatePairingSeed()
        let key1 = OffGridCrypto.deriveMessageKey(from: seed1)
        let key2 = OffGridCrypto.deriveMessageKey(from: seed2)
        XCTAssertNotEqual(
            key1.withUnsafeBytes { Data($0) },
            key2.withUnsafeBytes { Data($0) }
        )
    }

    // MARK: - Encrypt / Decrypt Roundtrip

    func testEncryptDecryptRoundtrip() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("hello from OffGrid".utf8)

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)
        let decrypted = try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: nonce, using: key)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptDecryptEmptyMessage() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data()

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)
        let decrypted = try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: nonce, using: key)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptDecryptLongMessage() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data(repeating: 0x42, count: 10_000)

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)
        let decrypted = try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: nonce, using: key)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptDecryptWithAssociatedData() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("metadata-bound message".utf8)
        let associatedData = OffGridCrypto.messageAssociatedData(
            id: "msg-001",
            sender: "alice",
            recipient: "bob",
            timestamp: "2026-04-20T12:00:00Z"
        )

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(
            plaintext: plaintext,
            using: key,
            authenticating: associatedData
        )
        let decrypted = try OffGridCrypto.decrypt(
            ciphertext: ciphertext,
            nonce: nonce,
            using: key,
            authenticating: associatedData
        )

        XCTAssertEqual(decrypted, plaintext)
    }

    // MARK: - Tampered Ciphertext Rejection

    func testTamperedCiphertextIsRejected() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("secret message".utf8)

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)

        // Flip one byte in the ciphertext
        var tampered = ciphertext
        tampered[0] ^= 0xFF

        XCTAssertThrowsError(
            try OffGridCrypto.decrypt(ciphertext: tampered, nonce: nonce, using: key)
        )
    }

    func testTamperedNonceIsRejected() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("secret message".utf8)

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)

        // Flip one byte in the nonce
        var tamperedNonce = nonce
        tamperedNonce[0] ^= 0xFF

        XCTAssertThrowsError(
            try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: tamperedNonce, using: key)
        )
    }

    func testTamperedAssociatedDataIsRejected() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("secret message".utf8)
        let associatedData = OffGridCrypto.messageAssociatedData(
            id: "msg-001",
            sender: "alice",
            recipient: "bob",
            timestamp: "2026-04-20T12:00:00Z"
        )
        let tamperedAssociatedData = OffGridCrypto.messageAssociatedData(
            id: "msg-001",
            sender: "mallory",
            recipient: "bob",
            timestamp: "2026-04-20T12:00:00Z"
        )

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(
            plaintext: plaintext,
            using: key,
            authenticating: associatedData
        )

        XCTAssertThrowsError(
            try OffGridCrypto.decrypt(
                ciphertext: ciphertext,
                nonce: nonce,
                using: key,
                authenticating: tamperedAssociatedData
            )
        )
    }

    func testEveryAuthenticatedEnvelopeFieldRejectsTampering() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("metadata-bound secret".utf8)
        let associatedData = OffGridCrypto.messageAssociatedData(
            id: "msg-001",
            sender: "alice",
            recipient: "bob",
            timestamp: "2026-04-20T12:00:00Z"
        )

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(
            plaintext: plaintext,
            using: key,
            authenticating: associatedData
        )

        let tamperedFields = [
            ("id", OffGridCrypto.messageAssociatedData(id: "msg-002", sender: "alice", recipient: "bob", timestamp: "2026-04-20T12:00:00Z")),
            ("from", OffGridCrypto.messageAssociatedData(id: "msg-001", sender: "mallory", recipient: "bob", timestamp: "2026-04-20T12:00:00Z")),
            ("to", OffGridCrypto.messageAssociatedData(id: "msg-001", sender: "alice", recipient: "mallory", timestamp: "2026-04-20T12:00:00Z")),
            ("timestamp", OffGridCrypto.messageAssociatedData(id: "msg-001", sender: "alice", recipient: "bob", timestamp: "2026-04-20T12:00:01Z"))
        ]

        for (field, tamperedAssociatedData) in tamperedFields {
            XCTAssertThrowsError(
                try OffGridCrypto.decrypt(
                    ciphertext: ciphertext,
                    nonce: nonce,
                    using: key,
                    authenticating: tamperedAssociatedData
                ),
                "Tampering authenticated envelope field '\(field)' should be rejected"
            )
        }
    }

    // MARK: - Wrong Key Rejection

    func testWrongKeyIsRejected() throws {
        let seed1 = OffGridCrypto.generatePairingSeed()
        let seed2 = OffGridCrypto.generatePairingSeed()
        let key1 = OffGridCrypto.deriveMessageKey(from: seed1)
        let key2 = OffGridCrypto.deriveMessageKey(from: seed2)
        let plaintext = Data("secret message".utf8)

        let (nonce, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key1)

        XCTAssertThrowsError(
            try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: nonce, using: key2)
        )
    }

    // MARK: - Nonce Uniqueness

    func testNoncesAreUnique() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("test".utf8)

        var nonces = Set<Data>()
        for _ in 0..<100 {
            let (nonce, _) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)
            nonces.insert(nonce)
        }

        // All 100 nonces must be distinct
        XCTAssertEqual(nonces.count, 100)
    }

    // MARK: - Nonce Size

    func testNonceIs12Bytes() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("test".utf8)

        let (nonce, _) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)
        XCTAssertEqual(nonce.count, 12)
    }

    func testInvalidNonceLengthIsRejected() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("test".utf8)
        let (_, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)

        XCTAssertThrowsError(
            try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: Data(repeating: 0, count: 8), using: key)
        )
    }

    func testCiphertextWithoutTagIsRejected() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)

        XCTAssertThrowsError(
            try OffGridCrypto.decrypt(ciphertext: Data(repeating: 0, count: 8), nonce: Data(repeating: 0, count: 12), using: key)
        )
    }

    // MARK: - Ciphertext Is Not Plaintext

    func testCiphertextDiffersFromPlaintext() throws {
        let seed = OffGridCrypto.generatePairingSeed()
        let key = OffGridCrypto.deriveMessageKey(from: seed)
        let plaintext = Data("do not leak this".utf8)

        let (_, ciphertext) = try OffGridCrypto.encrypt(plaintext: plaintext, using: key)
        XCTAssertNotEqual(ciphertext, plaintext)
    }
}
