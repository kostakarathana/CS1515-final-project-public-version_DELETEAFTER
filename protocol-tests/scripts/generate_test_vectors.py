#!/usr/bin/env python3
"""Generate cross-platform test vectors for OffGrid protocol.

Uses deterministic inputs so Python and Swift can verify the same
HKDF-SHA256 and AES-GCM outputs.
"""

import json
from base64 import b64encode
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives.hashes import SHA256

VECTORS_DIR = Path(__file__).resolve().parent.parent / "test_vectors"

# Must match OffGridCrypto.messageKeyInfo exactly.
MESSAGE_KEY_INFO = b"offgrid-message-key-v1"


def derive_message_key(pairing_seed: bytes) -> bytes:
    """HKDF-SHA256: ikm=seed, salt=None, info=MESSAGE_KEY_INFO, len=32."""
    hkdf = HKDF(
        algorithm=SHA256(),
        length=32,
        salt=None,
        info=MESSAGE_KEY_INFO,
    )
    return hkdf.derive(pairing_seed)


def associated_data(message_id: str, sender: str, recipient: str, timestamp: str) -> bytes:
    """Canonical AES-GCM associated data for relay-visible envelope metadata."""
    return f"id={message_id}\nfrom={sender}\nto={recipient}\ntimestamp={timestamp}".encode()


def encrypt(plaintext: bytes, key: bytes, nonce: bytes, aad: bytes) -> bytes:
    """AES-256-GCM encrypt. Returns ciphertext + 16-byte tag."""
    aesgcm = AESGCM(key)
    return aesgcm.encrypt(nonce, plaintext, aad)


def b64(data: bytes) -> str:
    return b64encode(data).decode()


def generate_vectors() -> list[dict]:
    vectors = []

    # --- Vector 1: basic "hello" message ---
    seed1 = bytes(range(32))  # 0x00..0x1f
    key1 = derive_message_key(seed1)
    nonce1 = bytes(12)  # 12 zero bytes
    plaintext1 = b"hello"
    aad1 = associated_data("vector-001", "alice", "bob", "2026-04-20T12:00:00Z")
    ciphertext1 = encrypt(plaintext1, key1, nonce1, aad1)

    vectors.append({
        "name": "basic_hello",
        "pairing_seed": b64(seed1),
        "derived_key": b64(key1),
        "nonce": b64(nonce1),
        "associated_data": b64(aad1),
        "plaintext": b64(plaintext1),
        "ciphertext": b64(ciphertext1),
    })

    # --- Vector 2: empty plaintext ---
    seed2 = bytes([0xFF] * 32)
    key2 = derive_message_key(seed2)
    nonce2 = bytes([0x01] * 12)
    plaintext2 = b""
    aad2 = associated_data("vector-002", "alice", "bob", "2026-04-20T12:00:01Z")
    ciphertext2 = encrypt(plaintext2, key2, nonce2, aad2)

    vectors.append({
        "name": "empty_plaintext",
        "pairing_seed": b64(seed2),
        "derived_key": b64(key2),
        "nonce": b64(nonce2),
        "associated_data": b64(aad2),
        "plaintext": b64(plaintext2),
        "ciphertext": b64(ciphertext2),
    })

    # --- Vector 3: longer message ---
    seed3 = bytes([0xAB] * 32)
    key3 = derive_message_key(seed3)
    nonce3 = bytes(range(12))  # 0x00..0x0b
    plaintext3 = b"OffGrid end-to-end encrypted message test vector"
    aad3 = associated_data("vector-003", "carol", "dave", "2026-04-20T12:00:02Z")
    ciphertext3 = encrypt(plaintext3, key3, nonce3, aad3)

    vectors.append({
        "name": "longer_message",
        "pairing_seed": b64(seed3),
        "derived_key": b64(key3),
        "nonce": b64(nonce3),
        "associated_data": b64(aad3),
        "plaintext": b64(plaintext3),
        "ciphertext": b64(ciphertext3),
    })

    # --- Vector 4: unicode message ---
    seed4 = bytes([0x42] * 32)
    key4 = derive_message_key(seed4)
    nonce4 = bytes([0xDE, 0xAD, 0xBE, 0xEF] * 3)  # 12 bytes
    plaintext4 = "🔒 secure message 🔑".encode("utf-8")
    aad4 = associated_data("vector-004", "eve", "frank", "2026-04-20T12:00:03Z")
    ciphertext4 = encrypt(plaintext4, key4, nonce4, aad4)

    vectors.append({
        "name": "unicode_message",
        "pairing_seed": b64(seed4),
        "derived_key": b64(key4),
        "nonce": b64(nonce4),
        "associated_data": b64(aad4),
        "plaintext": b64(plaintext4),
        "ciphertext": b64(ciphertext4),
    })

    return vectors


def main():
    vectors = generate_vectors()

    VECTORS_DIR.mkdir(parents=True, exist_ok=True)
    out_path = VECTORS_DIR / "vectors.json"
    with open(out_path, "w") as f:
        json.dump({"vectors": vectors}, f, indent=2)
        f.write("\n")

    print(f"Generated {len(vectors)} test vectors -> {out_path}")
    for v in vectors:
        print(f"  - {v['name']}")


if __name__ == "__main__":
    main()
