# Threat Model

## Scope

This document describes the adversary model for OffGrid's MVP. It defines what the system defends against, what it does not, and the assumptions under which security properties hold.

---

## Adversary: The Relay Server

The primary adversary is the relay server itself. The server may be:

- **Honest-but-curious** — follows the protocol but attempts to read stored messages.
- **Actively malicious** — modifies ciphertexts, replays old messages, drops messages, or serves incorrect data.
- **Compromised** — an external attacker has gained full access to the server, including all stored data and network traffic.
- **Logging all traffic** — recording every request, response, ciphertext, nonce, timestamp, and routing metadata.

The server has access to:

| Data                  | Visible to server? |
| --------------------- | ------------------ |
| Sender identifier     | Yes                |
| Recipient identifier  | Yes                |
| Message ID            | Yes                |
| Nonce (base64)        | Yes                |
| Ciphertext (base64)   | Yes                |
| Timestamp             | Yes                |
| Message size          | Yes (ciphertext length) |
| Plaintext             | **No**             |
| Pairing seed          | **No**             |
| Message key           | **No**             |
| Key derivation inputs | **No**             |

The demo `GET /debug/messages` endpoint exposes only the same relay-visible envelope data listed above. It exists so the project can show the relay's view during evaluation.

---

## Trusted Components

The following are assumed to be uncompromised:

### User devices

Both the initiator's and scanner's iOS devices are assumed to be free of malware, have functional OS-level crypto libraries (CryptoKit), and have not been physically tampered with.

### In-person QR pairing process

The QR code exchange happens in person. No network intermediary is involved. An attacker cannot observe, intercept, or modify the QR code during the pairing process.

### OS cryptographic libraries

CryptoKit (iOS) and Python `cryptography` are assumed to correctly implement HKDF, AES-GCM, and ChaCha20-Poly1305.

---

## Security Goals

Under the assumptions above:

1. **Message confidentiality** — The relay server cannot recover plaintext message contents from stored ciphertexts.
2. **Ciphertext integrity** — Modified ciphertexts are detected and rejected during decryption. The authentication tag in AES-GCM / ChaCha20-Poly1305 ensures this.
3. **Ciphertext authenticity** — Only a party holding the message key can produce valid ciphertext that the recipient will accept.
4. **Authenticated envelope metadata** — The current client binds `id`, `from`, `to`, and `timestamp` into AES-GCM associated data. These fields remain visible, but tampering with them is detected.
5. **Server exclusion** — The relay server is not part of the trusted computing base for message confidentiality. Compromising the server does not compromise message contents.

---

## Non-Goals (MVP)

The following are explicitly **not** defended against:

### Metadata analysis

The server can observe who talks to whom, when, how often, and the size of each message. OffGrid does not attempt to hide metadata. A traffic analysis adversary could infer communication patterns.

### Replay attacks

The server could re-deliver a previously valid ciphertext. The current iOS client suppresses duplicate message IDs during a running app session, but this is not a protocol-level replay defense. The MVP does not include durable sequence numbers, counters, or a ratchet.

### Forward secrecy

A single message key is used for all messages in a pairing session. If the key is compromised, all past and future messages encrypted under that key are exposed. A ratcheting protocol (like Signal's Double Ratchet) would mitigate this; OffGrid does not implement one.

### Endpoint compromise

If an attacker gains access to a user's device — the pairing seed, message key, or decrypted messages stored locally — all security properties are lost. OffGrid assumes devices are secure.

### Denial of service

The server could drop all messages, refuse connections, or return garbage. OffGrid does not attempt to guarantee availability.

### Sealed sender

The server always knows the sender and recipient of each message. There is no metadata-hiding envelope.

### Deniability

There is no cryptographic deniability mechanism. A party holding the message key can produce valid ciphertext, but OffGrid does not provide formal deniability guarantees.

---

## Attack Scenarios

| Attack                              | Outcome                                      |
| ----------------------------------- | -------------------------------------------- |
| Server reads stored ciphertext      | Cannot recover plaintext (no key)            |
| Server modifies ciphertext in transit | Recipient's AEAD decryption fails (rejected) |
| Server modifies authenticated envelope metadata | Recipient's AEAD decryption fails (rejected) |
| Server replays old message          | Recipient decrypts successfully (not detected in MVP) |
| Server drops message                | Message not delivered (no availability guarantee) |
| Server logs all metadata            | Sender/recipient/timing visible (metadata not protected) |
| Attacker compromises server DB      | Only ciphertext and metadata exposed         |
| Attacker compromises user device    | All security properties lost (out of scope)  |
| Attacker intercepts QR code         | Out of scope (in-person assumption)          |

---

## Summary

OffGrid's threat model is narrow by design. The system demonstrates one focused security boundary: **the relay server cannot read message contents**, given uncompromised endpoints and a secure in-person pairing. All other properties (metadata hiding, forward secrecy, replay protection, deniability) are explicitly out of scope for the MVP.
