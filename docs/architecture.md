# System Architecture


## iOS Client

The iOS client is a SwiftUI application with the following internal structure:

```
ios/OffGrid/
├── Views/          UI screens (SwiftUI)
├── Models/         Data structures
├── Crypto/         Key derivation, encryption, decryption
├── Networking/     Relay server HTTP client
└── Storage/        Local persistence (Keychain, etc.)
```

### Responsibilities

- Generate pairing seed and display QR code
- Scan QR code and decode pairing seed
- Store peer relay identifiers from QR payloads
- Derive message key via HKDF
- Encrypt outgoing messages (AES-256-GCM)
- Decrypt incoming messages and verify authentication
- Store pairing state and keys in secure local storage
- Communicate with the relay server over HTTPS

### Key Boundaries

- **Crypto layer** is isolated from UI. No cryptographic logic in SwiftUI views.
- **Networking layer** is isolated from UI. Views do not make HTTP calls directly.
- **Crypto layer** never sends plaintext or keys to the networking layer.

---

## Relay Server

The relay server is a Python FastAPI application:

```
server/
├── app/
│   ├── main.py       FastAPI app entry point
│   ├── models.py     Pydantic message schema
│   ├── routes.py     API endpoints
│   └── store.py      In-memory message storage
└── tests/
    └── test_relay.py
```

### Responsibilities

- Accept encrypted message objects via `POST /messages`
- Store messages in memory keyed by recipient
- Return messages via `GET /messages/{recipient}`
- Return ciphertext-only demo evidence via `GET /debug/messages`
- Validate message shape (required fields, non-empty)
- Respond to health checks via `GET /health`

### What the Server Does NOT Do

- Encrypt or decrypt anything
- Generate, store, or receive encryption keys
- Interpret nonce or ciphertext fields
- Accept plaintext or secret fields in message payloads
- Validate message contents beyond shape
- Persist data across restarts (MVP)

The debug endpoint is for research/demo inspection only. It returns the same encrypted envelope fields the relay already stores and must not include plaintext, pairing seeds, or derived keys.

---

## QR Pairing Channel

The QR code provides an **out-of-band channel** — it exists outside the network. This is what removes the relay server from the trusted computing base:

```
Traditional messaging:
  Client ←──key exchange──▶ Server ←──key exchange──▶ Client
  (server participates in key establishment)

OffGrid:
  Client ←──QR scan (in person)──▶ Client
  Client ←──ciphertext only──▶ Server ←──ciphertext only──▶ Client
  (server excluded from key establishment)
```

Because key material is established through physical proximity rather than through the server, the server never has the opportunity to learn or influence the encryption keys.

---

## Data Flow

### Pairing

```
Alice                                    Bob
  │                                       │
  │  1. Generate pairing_seed (32 bytes)  │
  │  2. Display QR with seed + relay ID   │
  │                                       │
  │  ◄──── 3. Bob scans QR ─────────────►│
  │                                       │
  │  4. HKDF → message_key               │  4. HKDF → message_key
  │  5. Store key locally                 │  5. Store key locally
```

After a one-way QR scan, only the scanner immediately knows the initiator's relay ID. The initiator keeps a pending contact until the scanner sends the first valid encrypted message or until a reciprocal QR scan is performed.

### Messaging

```
Alice                    Relay Server               Bob
  │                          │                        │
  │  1. Encrypt(msg + AAD)   │                        │
  │  2. POST /messages ─────▶│                        │
  │                          │  3. Store ciphertext   │
  │                          │                        │
  │                          │◄── 4. GET /messages/<bob relay ID>
  │                          │  5. Return ciphertext ─▶│
  │                          │                        │  6. Decrypt(msg)
  │                          │                        │  7. Verify auth tag
  │                          │                        │  8. Display plaintext
```

---

## Trust Boundaries

| Boundary                      | Trust level                              |
| ----------------------------- | ---------------------------------------- |
| iOS device (local)            | Trusted — controls keys and plaintext    |
| QR channel (in person)        | Trusted — no network intermediary        |
| Relay server                  | Untrusted — sees only ciphertext/metadata|
| Network (HTTPS)               | Untrusted — TLS for transport, not for message confidentiality |

Message confidentiality does not depend on TLS. Even if TLS is stripped, the attacker sees only the same ciphertext the relay server stores. Confidentiality comes from the AEAD layer, not the transport layer.

AES-GCM associated data binds the visible `id`, `from`, `to`, and `timestamp` fields to the authentication tag. Those fields remain visible to the relay, but tampering with them causes client-side decryption to fail.
