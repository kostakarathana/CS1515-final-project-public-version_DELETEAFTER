import CryptoKit
import Foundation
import XCTest
@testable import OffGridCrypto

/// Cross-platform test vector verification.
///
/// Reads vectors.json and verifies that Swift CryptoKit produces the
/// expected results for:
/// - HKDF-SHA256 key derivation
/// - AES-256-GCM encryption
/// - AES-256-GCM decryption
/// - Tampered ciphertext rejection
final class TestVectorTests: XCTestCase {

    struct VectorFile: Decodable {
        let vectors: [Vector]
    }

    struct Vector: Decodable {
        let name: String
        let pairing_seed: String  // base64
        let derived_key: String   // base64
        let nonce: String         // base64
        let associated_data: String // base64
        let plaintext: String     // base64
        let ciphertext: String    // base64
    }

    private func loadVectors() throws -> [Vector] {
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: "vectors", withExtension: "json", subdirectory: "Resources")
            ?? Bundle.module.url(forResource: "vectors", withExtension: "json") {
            let data = try Data(contentsOf: url)
            let file = try JSONDecoder().decode(VectorFile.self, from: data)
            return file.vectors
        }
        #endif

        let bundle = Bundle(for: TestVectorTests.self)
        let url = bundle.url(forResource: "vectors", withExtension: "json", subdirectory: "Resources")
            ?? bundle.url(forResource: "vectors", withExtension: "json")

        guard let url else {
            XCTFail("vectors.json not found in test bundle")
            return []
        }
        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(VectorFile.self, from: data)
        return file.vectors
    }

    // MARK: - Key Derivation

    func testKeyDerivationMatchesPython() throws {
        let vectors = try loadVectors()
        XCTAssertFalse(vectors.isEmpty, "No vectors loaded")

        for v in vectors {
            let seed = Data(base64Encoded: v.pairing_seed)!
            let expectedKey = Data(base64Encoded: v.derived_key)!

            let derivedKey = OffGridCrypto.deriveMessageKey(from: seed)
            let derivedKeyData = derivedKey.withUnsafeBytes { Data($0) }

            XCTAssertEqual(derivedKeyData, expectedKey,
                           "Key derivation mismatch for vector '\(v.name)'")
        }
    }

    // MARK: - Encryption

    func testEncryptionMatchesPython() throws {
        let vectors = try loadVectors()

        for v in vectors {
            let seed = Data(base64Encoded: v.pairing_seed)!
            let nonce = Data(base64Encoded: v.nonce)!
            let associatedData = Data(base64Encoded: v.associated_data)!
            let plaintext = Data(base64Encoded: v.plaintext)!
            let expectedCiphertext = Data(base64Encoded: v.ciphertext)!

            let key = OffGridCrypto.deriveMessageKey(from: seed)

            // Encrypt with the deterministic nonce from the vector
            let gcmNonce = try AES.GCM.Nonce(data: nonce)
            let sealed = try AES.GCM.seal(plaintext, using: key, nonce: gcmNonce, authenticating: associatedData)
            guard let combined = sealed.combined else {
                XCTFail("Failed to get combined for '\(v.name)'")
                continue
            }
            // Strip the 12-byte nonce prefix to get ciphertext+tag
            let ciphertextWithTag = Data(combined.dropFirst(12))

            XCTAssertEqual(ciphertextWithTag, expectedCiphertext,
                           "Encryption mismatch for vector '\(v.name)'")
        }
    }

    // MARK: - Decryption

    func testDecryptionMatchesPython() throws {
        let vectors = try loadVectors()

        for v in vectors {
            let seed = Data(base64Encoded: v.pairing_seed)!
            let nonce = Data(base64Encoded: v.nonce)!
            let associatedData = Data(base64Encoded: v.associated_data)!
            let plaintext = Data(base64Encoded: v.plaintext)!
            let ciphertext = Data(base64Encoded: v.ciphertext)!

            let key = OffGridCrypto.deriveMessageKey(from: seed)

            // Decrypt using OffGridCrypto.decrypt
            let decrypted = try OffGridCrypto.decrypt(
                ciphertext: ciphertext, nonce: nonce, using: key, authenticating: associatedData)

            XCTAssertEqual(decrypted, plaintext,
                           "Decryption mismatch for vector '\(v.name)'")
        }
    }

    // MARK: - Tampered Ciphertext

    func testTamperedVectorCiphertextIsRejected() throws {
        let vectors = try loadVectors()

        for v in vectors {
            let seed = Data(base64Encoded: v.pairing_seed)!
            let nonce = Data(base64Encoded: v.nonce)!
            let associatedData = Data(base64Encoded: v.associated_data)!
            var ciphertext = Data(base64Encoded: v.ciphertext)!

            let key = OffGridCrypto.deriveMessageKey(from: seed)

            // Flip first byte
            ciphertext[0] ^= 0xFF

            XCTAssertThrowsError(
                try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: nonce, using: key, authenticating: associatedData),
                "Tampered ciphertext should be rejected for vector '\(v.name)'"
            )
        }
    }

    func testTamperedAssociatedDataIsRejected() throws {
        let vectors = try loadVectors()

        for v in vectors {
            let seed = Data(base64Encoded: v.pairing_seed)!
            let nonce = Data(base64Encoded: v.nonce)!
            var associatedData = Data(base64Encoded: v.associated_data)!
            let ciphertext = Data(base64Encoded: v.ciphertext)!

            let key = OffGridCrypto.deriveMessageKey(from: seed)
            associatedData.append(Data("\nmodified=true".utf8))

            XCTAssertThrowsError(
                try OffGridCrypto.decrypt(ciphertext: ciphertext, nonce: nonce, using: key, authenticating: associatedData),
                "Tampered associated data should be rejected for vector '\(v.name)'"
            )
        }
    }
}
