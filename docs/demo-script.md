# OffGrid Demo Script

This script demonstrates the OffGrid goal: two clients establish shared key material through in-person QR pairing, send ciphertext through an untrusted relay, decrypt locally, and reject tampering.

## Setup

1. Start the relay:

   ```bash
   cd server
   source .venv/bin/activate
   uvicorn app.main:app --reload --port 8001
   ```

2. Launch the iOS app on two simulators or devices.

3. Confirm both clients use the same relay URL:

   ```text
   http://127.0.0.1:8001
   ```

   For physical devices, replace this with a reachable relay URL on the same lab network.

## Pairing

For a two-simulator demo:

1. On the first simulator, open Pair and tap Use Alice.
2. On the second simulator, open Pair and tap Use Bob.
3. Both clients now have stable demo relay IDs and the same local pairing seed.

For a physical-device demo:

1. On Alice's device, open Pair.
2. Enter Alice's display name.
3. Tap Generate QR.
4. On Bob's device, open Pair and scan Alice's QR.
5. Bob now has Alice's relay ID and the shared pairing seed.

For a one-way MVP demo, Bob sends the first message. Alice learns Bob's relay ID from the first authenticated incoming envelope after successful decryption. For a cleaner bidirectional demo, repeat the scan in the other direction so both devices know each other's relay IDs before sending.

## Send And Receive

1. On Bob's device, open Chats and select Alice.
2. Send a short message.
3. On Alice's device, select Bob and tap refresh.
4. Alice should see the decrypted plaintext locally.

Expected result: the relay transports the message, but only the recipient device decrypts it.

## Relay Evidence

1. Open Checks.
2. Tap Load relay envelopes.
3. Show that the relay-visible data contains only:
   - message ID
   - sender relay ID
   - recipient relay ID
   - nonce
   - ciphertext
   - timestamp
   - ciphertext byte count

Expected result: no plaintext, pairing seed, derived key, or key derivation input appears in the relay evidence view.

## Tamper Demo

1. Open Checks.
2. Tap Run tamper demo.
3. Confirm all checks pass:
   - ciphertext changed
   - nonce changed
   - message ID changed
   - sender changed
   - recipient changed
   - timestamp changed

Expected result: AES-GCM authentication rejects each modified input before plaintext is exposed.

## Talking Points

- Pairing material is exchanged out-of-band through QR, not through the server.
- The message key is derived locally with HKDF-SHA256.
- Messages are encrypted locally with AES-256-GCM.
- The relay is untrusted and stores only ciphertext plus routing metadata.
- Metadata, replay attacks, endpoint compromise, and forward secrecy are explicitly outside the MVP guarantees.

## Verification Commands

Run these before presenting:

```bash
cd server
source .venv/bin/activate
pytest
```

```bash
python3 protocol-tests/scripts/verify_test_vectors.py
```

```bash
xcodebuild -project ios/OffGrid.xcodeproj \
  -scheme OffGrid \
  -destination 'platform=iOS Simulator,name=iPhone 16,OS=18.5' \
  test
```
