import CryptoKit
import Foundation

/// OffGrid cryptographic operations.
///
/// All methods use Apple CryptoKit (HKDF-SHA256, AES-256-GCM).
public enum OffGridCrypto {
    public static let pairingSeedByteCount = 32
    public static let messageKeyByteCount = 32
    public static let nonceByteCount = 12
    public static let gcmTagByteCount = 16

    // MARK: - Pairing

    /// Generate a cryptographically random 32-byte pairing seed.
    public static func generatePairingSeed() -> Data {
        var bytes = [UInt8](repeating: 0, count: pairingSeedByteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "CSPRNG failure")
        return Data(bytes)
    }

    /// Return a short human-readable verification code derived from the seed.
    ///
    /// This is intentionally a SHA-256 digest prefix, not raw seed bytes.
    public static func pairingFingerprint(from pairingSeed: Data) -> String {
        let digest = SHA256.hash(data: pairingSeed)
        let hex = digest.prefix(8).map { String(format: "%02X", $0) }.joined()
        return stride(from: 0, to: hex.count, by: 4).map {
            let start = hex.index(hex.startIndex, offsetBy: $0)
            let end = hex.index(start, offsetBy: 4)
            return String(hex[start..<end])
        }.joined(separator: " ")
    }

    // MARK: - Key Derivation

    /// Domain separator for message key derivation.
    /// Must match exactly across all platforms (see protocol-tests/).
    static let messageKeyInfo = "offgrid-message-key-v1"

    /// Derive a 256-bit message key from a pairing seed using HKDF-SHA256.
    public static func deriveMessageKey(from pairingSeed: Data) -> SymmetricKey {
        let inputKey = SymmetricKey(data: pairingSeed)
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: inputKey,
            info: Data(messageKeyInfo.utf8),
            outputByteCount: messageKeyByteCount
        )
    }

    /// Canonical associated data for binding relay-visible envelope metadata
    /// to the AES-GCM authentication tag.
    public static func messageAssociatedData(
        id: String,
        sender: String,
        recipient: String,
        timestamp: String
    ) -> Data {
        Data("id=\(id)\nfrom=\(sender)\nto=\(recipient)\ntimestamp=\(timestamp)".utf8)
    }

    // MARK: - Encryption

    /// Encrypt plaintext using AES-256-GCM with a random nonce.
    ///
    /// Returns `(nonce, ciphertext)` where ciphertext includes the GCM auth tag.
    /// The nonce is 12 bytes, randomly generated.
    public static func encrypt(
        plaintext: Data,
        using key: SymmetricKey,
        authenticating associatedData: Data = Data()
    ) throws -> (nonce: Data, ciphertext: Data) {
        let nonce = AES.GCM.Nonce()
        let sealed = try AES.GCM.seal(plaintext, using: key, nonce: nonce, authenticating: associatedData)
        guard let combined = sealed.combined else {
            throw OffGridCryptoError.encryptionFailed
        }
        // combined = nonce (12) + ciphertext + tag (16)
        // We return nonce separately for the wire format, so strip it.
        let nonceData = Data(nonce)
        let ciphertextWithTag = combined.dropFirst(12)
        return (nonce: nonceData, ciphertext: Data(ciphertextWithTag))
    }

    // MARK: - Decryption

    /// Decrypt ciphertext using AES-256-GCM.
    ///
    /// Authentication is verified before any plaintext is returned.
    /// If the ciphertext or nonce has been modified, this throws.
    public static func decrypt(
        ciphertext: Data,
        nonce nonceData: Data,
        using key: SymmetricKey,
        authenticating associatedData: Data = Data()
    ) throws -> Data {
        guard nonceData.count == nonceByteCount else {
            throw OffGridCryptoError.invalidNonce
        }
        guard ciphertext.count >= gcmTagByteCount else {
            throw OffGridCryptoError.invalidCiphertext
        }

        // Reconstruct the combined representation: nonce + ciphertext + tag
        let combined = nonceData + ciphertext
        let sealedBox = try AES.GCM.SealedBox(combined: combined)
        return try AES.GCM.open(sealedBox, using: key, authenticating: associatedData)
    }
}

// MARK: - Errors

public enum OffGridCryptoError: Error {
    case encryptionFailed
    case invalidNonce
    case invalidCiphertext
}
