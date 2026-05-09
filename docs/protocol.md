# Protocol Flow

This document describes the step-by-step protocol for OffGrid pairing and messaging.

---

## Phase 1: Pairing (Out-of-Band)

Pairing requires both users to be physically present.

```
Initiator (Alice)                          Scanner (Bob)
─────────────────                          ─────────────
1. Generate 32-byte random pairing_seed
2. Encode pairing_seed, display name, and relayID as QR code
3. Display QR code on screen
4. Scan QR code with camera
                                           5. Decode pairing_seed and relayID from QR
6. Both devices now hold pairing_seed
```

The MVP supports a one-way QR exchange. After Bob scans Alice's QR, Bob can immediately address Alice's relay mailbox. Alice stores the generated seed as a pending peer until Bob sends the first encrypted message; after Alice successfully decrypts that message, she learns Bob's relay identifier from the authenticated envelope. For a cleaner live demo, the users can also perform a reciprocal QR scan so both devices know each other's relay IDs before either sends.

### Requirements

- The pairing seed must be generated using a cryptographically secure random number generator (`SecRandomCopyBytes` on iOS).
- The QR code must be displayed with high contrast for reliable scanning.
- The pairing seed is never transmitted over the network.
- After pairing, both devices store the seed locally in secure storage (Keychain on iOS).
- The relay ID in the QR payload is non-secret routing metadata. It lets the peer address the local relay mailbox without giving the relay any key material.

---

## Phase 2: Key Derivation (Local)

Both clients independently derive the same message key:

```
message_key = HKDF-SHA256(
    ikm  = pairing_seed,       // 32 bytes from QR pairing
    salt = "",                  // empty for MVP
    info = "offgrid-message-key-v1",
    len  = 32                   // 256-bit output
)
```

### Why HKDF?

The pairing seed is high-entropy random data, so HKDF's extract step is straightforward. The expand step with a domain-specific `info` string ensures the derived key is bound to its intended purpose. If future versions need multiple keys (e.g., separate keys for each direction), different `info` strings can derive independent keys from the same seed.

### Requirements

- Both clients must use identical HKDF parameters.
- The `info` string must match exactly, including version suffix.
- Cross-platform test vectors (in `protocol-tests/`) verify that Swift and Python produce identical output.

---

## Phase 3: Sending a Message

```
Alice (sender)                             Relay Server
──────────────                             ────────────
1. Compose plaintext message
2. Generate random 12-byte nonce
3. Build associated data from envelope metadata:
     aad = "id=<id>\nfrom=<sender>\nto=<recipient>\ntimestamp=<timestamp>"
4. Encrypt plaintext with AES-256-GCM:
     ciphertext = AES-GCM.seal(
       key  = message_key,
       nonce = nonce,
       aad   = aad,
       plaintext = message_bytes
     )
5. Base64-encode nonce and ciphertext
6. Construct message object:
     {
       "id": "uuid-v4",
       "from": "<sender relay ID>",
       "to": "<recipient relay ID>",
       "nonce": "<base64>",
       "ciphertext": "<base64>",
       "timestamp": "<ISO 8601>"
     }
7. POST /messages →                        8. Validate shape
                                           9. Store in memory keyed by recipient
                                          10. Return 201 Created
```

### Requirements

- Every message must use a freshly generated random nonce.
- The plaintext is UTF-8 encoded before encryption.
- The ciphertext includes the GCM authentication tag (CryptoKit does this automatically).
- The authentication tag covers ciphertext plus the canonical associated data fields (`id`, `from`, `to`, `timestamp`).
- The server never sees plaintext or the message key.

---

## Phase 4: Receiving a Message

```
Relay Server                               Bob (recipient)
────────────                               ───────────────
                                           1. GET /messages/<bob relay ID>
2. Return stored messages →
                                           3. For each message:
                                              a. Base64-decode nonce and ciphertext
                                              b. Rebuild associated data from id/from/to/timestamp
                                              c. Decrypt with AES-256-GCM:
                                                   plaintext = AES-GCM.open(
                                                     key        = message_key,
                                                     nonce      = nonce,
                                                     aad        = aad,
                                                     ciphertext = ciphertext
                                                   )
                                              d. If authentication fails → reject
                                              e. If authentication succeeds → display
```

### Requirements

- Decryption must authenticate before exposing any output.
- If the ciphertext, nonce, or authenticated envelope metadata has been modified, decryption must fail.
- If decryption fails, the message is discarded. No partial plaintext is returned.

---

## Phase 5: Tamper Detection

If the relay server (or any intermediary) modifies the ciphertext:

```
Attacker modifies ciphertext bytes
  ↓
Bob receives modified ciphertext
  ↓
AES-GCM authentication check fails
  ↓
Decryption rejected — no plaintext exposed
```

This is the core security guarantee: authenticated encryption ensures that any modification to the ciphertext, nonce, authentication tag, or authenticated envelope fields causes decryption to fail.

The iOS debug screen includes a local tamper demo that exercises the same rule without exposing secrets. It generates temporary local key material, encrypts a sample message, then verifies that edits to ciphertext, nonce, `id`, `from`, `to`, or `timestamp` are rejected.

---

## Phase 6: Relay Evidence

For research demos, the relay exposes a debug endpoint:

```
GET /debug/messages
```

This endpoint returns only the opaque encrypted envelopes already stored by the relay:

```json
{
  "id": "uuid",
  "from": "sender relay id",
  "to": "recipient relay id",
  "nonce": "base64",
  "ciphertext": "base64 ciphertext plus tag",
  "timestamp": "iso8601"
}
```

It does not return plaintext, pairing seeds, derived message keys, or key derivation inputs. Its purpose is evidentiary: during the demo, the presenter can show that the relay's observable state is limited to routing metadata plus ciphertext.

---

## Summary

| Phase          | Where it happens | Network involved? |
| -------------- | ---------------- | ----------------- |
| Pairing        | In person        | No                |
| Key derivation | Each device      | No                |
| Encryption     | Sender device    | No                |
| Transport      | Relay server     | Yes               |
| Decryption     | Recipient device | No                |

The relay server participates only in transport. All cryptographic operations happen locally on the clients.
