#!/usr/bin/env python3
"""Verify test vectors using the Python cryptography library.

Reads vectors.json and checks that:
1. Key derivation matches the expected derived_key.
2. Encryption with the given nonce produces the expected ciphertext.
3. Decryption recovers the original plaintext.
4. Tampered ciphertext is rejected.
"""

import json
import sys
from base64 import b64decode
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives.hashes import SHA256

VECTORS_PATH = Path(__file__).resolve().parent.parent / "test_vectors" / "vectors.json"
MESSAGE_KEY_INFO = b"offgrid-message-key-v1"


def derive_message_key(pairing_seed: bytes) -> bytes:
    hkdf = HKDF(
        algorithm=SHA256(),
        length=32,
        salt=None,
        info=MESSAGE_KEY_INFO,
    )
    return hkdf.derive(pairing_seed)


def main():
    if not VECTORS_PATH.exists():
        print(f"ERROR: {VECTORS_PATH} not found. Run generate_test_vectors.py first.")
        sys.exit(1)

    with open(VECTORS_PATH) as f:
        data = json.load(f)

    vectors = data["vectors"]
    passed = 0
    failed = 0

    for v in vectors:
        name = v["name"]
        seed = b64decode(v["pairing_seed"])
        expected_key = b64decode(v["derived_key"])
        nonce = b64decode(v["nonce"])
        associated_data = b64decode(v["associated_data"])
        plaintext = b64decode(v["plaintext"])
        expected_ct = b64decode(v["ciphertext"])

        # 1. Key derivation
        derived_key = derive_message_key(seed)
        if derived_key != expected_key:
            print(f"FAIL [{name}]: key derivation mismatch")
            failed += 1
            continue

        # 2. Encryption
        aesgcm = AESGCM(derived_key)
        actual_ct = aesgcm.encrypt(nonce, plaintext, associated_data)
        if actual_ct != expected_ct:
            print(f"FAIL [{name}]: encryption mismatch")
            failed += 1
            continue

        # 3. Decryption
        decrypted = aesgcm.decrypt(nonce, expected_ct, associated_data)
        if decrypted != plaintext:
            print(f"FAIL [{name}]: decryption mismatch")
            failed += 1
            continue

        # 4. Tampered ciphertext rejection
        tampered = bytearray(expected_ct)
        tampered[0] ^= 0xFF
        try:
            aesgcm.decrypt(nonce, bytes(tampered), associated_data)
            print(f"FAIL [{name}]: tampered ciphertext was not rejected")
            failed += 1
            continue
        except Exception:
            pass  # Expected: tampered ciphertext rejected

        # 5. Tampered associated data rejection
        try:
            aesgcm.decrypt(nonce, expected_ct, associated_data + b"\nmodified=true")
            print(f"FAIL [{name}]: tampered associated data was not rejected")
            failed += 1
            continue
        except Exception:
            pass  # Expected: tampered associated data rejected

        print(f"PASS [{name}]")
        passed += 1

    print(f"\n{passed}/{passed + failed} vectors passed")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
