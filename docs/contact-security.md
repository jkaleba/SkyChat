# C2 identity, NFC enrollment and storage design

Implementation baseline, 2026-11-08. This is an application protocol using standard
cryptographic formats, not an independently audited security claim. C2 adds trusted
contacts; it does not encrypt existing chat or grant group membership.

The C2 milestone below is historical. The later [private group channel](private-group-security.md)
uses these NFC-pinned identities to authenticate TLS 1.3 and automatically admits verified contacts
for each live group. Contact pairing alone still grants no membership.

## Cryptography and identity

Use Android Keystore P-256 signing keys, generated once per installation and never
exported to Dart or disk. Identify a device by SHA-256 of its DER SubjectPublicKeyInfo.
Use Nimbus JOSE + JWT 10.10 for compact JWS ES256 signing/verification, including
ECDSA signature encoding; do not implement elliptic-curve arithmetic or a key exchange.
Only ES256 and our exact protected header/type are accepted; no remote key URLs,
algorithm negotiation, unsigned tokens or caller-supplied private keys.

References: [JWS RFC 7515](https://www.rfc-editor.org/rfc/rfc7515.html),
[Nimbus](https://connect2id.com/products/nimbus-jose-jwt/download),
[Android Keystore](https://developer.android.com/privacy-and-security/keystore).
Hardware backing depends on the device; do not promise StrongBox on all phones.

## Android one-tap enrollment

On updated Android phones, choose **Contacts > Add contact** on both phones. Both phones stay unlocked in the pairing screen.
Once both show four words, separate them. Compare the words in order and save
on each phone that wants to keep the contact. Cancelling leaves that phone's
contact book untouched. Each endpoint still checks its own trusted contact
for authenticated calls and private-group connections.

The version 2 exchange uses the existing contact AID and bounded ISO-DEP
framing. Before learning the host identity and fresh nonce, the reader commits
to its own key, name and fresh 256-bit nonce with SHA-256. The host accepts a
single commitment per attempt. It returns its own identity, and the reader
reveals the committed fields and signs the ordered transcript. The host checks
the commitment and proof before returning its signed proof. Each phone checks
the peer's ES256 signature, role and full transcript. Four words encode the
first 24 transcript bits using a fixed list of 64 words. This short comparison
relies on the commitment preceding the host response and a fresh nonce per tap.

The NFC transfer is limited to 60 seconds. A completed transfer can be reviewed
after that deadline while the pairing screen stays foregrounded. Cancelling,
locking, or leaving the pairing screen discards the attempt. Accept saves only
the proven peer in the current attempt, atomically in the encrypted contact
book. A cancelled or failed attempt creates no contact. Existing verified
contacts retain their local names and blocked contacts cannot be paired again.
Previously stored pending entries still require a fresh successful pairing.
Version 1 peers need an update to pair again. Existing trusted contacts work
without re-pairing.

## Storage and lifecycle

Store identity metadata, contact public keys, names, legacy pending entries,
verified state and block state in a versioned AES-256-GCM encrypted file.
The encryption key is a separate non-exportable Android Keystore key. Fresh IV per
write, authenticated schema context, AtomicFile replacement and an application-wide
lock prevent torn/concurrent updates. Keep the file in noBackupFilesDir and disable
application backup/transfer of identity state. Never log keys, receipts or payloads.

Only create keys for an empty installation. Missing/inaccessible keys, corrupted
data or an unsupported schema fail closed and surface an actionable error; never
silently generate a replacement identity for existing contacts. An explicit reset
deletes contacts and keys and requires NFC pairing again. Uninstall/key loss has
the same trust consequence. Local deletion removes trust; blocking preserves a
tombstone and prevents incoming calls/re-pairing until explicit unblock. Neither
operation removes somebody from a chat group. Bound the store to 256 contacts.

## Binding to C3 calls

Use these signing identities to authenticate versioned directed call-control JWS
messages, including both identity fingerprints, group/session, call ID, fresh
session challenges, sequence numbers and the complete SDP/ICE contents. Verify
against the saved contact, never a key supplied by a signaling host. Signed SDP
binds the WebRTC DTLS fingerprint; WebRTC DTLS-SRTP supplies the media key exchange
and encryption. The host may route signaling but cannot substitute an endpoint.
No microphone before acceptance; no unverified/blocked contact may ring. Future
BLE discovery secrets/encrypted invitations need their own C4 design before use.

## Validation

Automate wrong-key/tampered signatures, algorithm/type rejection, replay/transcript
mixing, self-pairing, duplicates, independent acceptance and cancellation, block/delete, malformed
and oversized APDUs, and cancellation. Check encrypted file round trips, corruption
and key-loss behavior on Android. On two phones verify both NFC roles, interrupted
taps and process restart, and regress existing private group invitations. Software
checks alone do not close NFC or C1 physical acceptance.

## C2b implementation status

Implemented: Nimbus ES256 identity adapter, native Android Keystore signing and
AES-GCM storage keys, atomic encrypted no-backup contact store, serialized native
bridge and typed Dart repository. Pending/approval state survives serialization;
verified contacts are deduplicated and blocked contacts cannot be paired again.
All native unit tests and Flutter analysis pass, including new signature tampering,
wrong-key, restart, transcript, block/delete and failed-write tests. Device-backed
Keystore/file corruption and NFC acceptance still require physical validation.
No contact UI or production call feature is included in this storage milestone.

## Physical acceptance for one-tap pairing

1. Use updated Android builds on two phones. Tap once, wait for four words on
   both screens, separate, compare, and save in either order. Restart both apps.
2. Repeat with new identities and open Add contact at the same time. Have only one person save
   and the other cancel. Only the accepting phone should list the new contact.
3. Interrupt the tap before both screens are ready, cancel and retry. Repeat
   with a locked phone and a blocked contact. Verify there is no new trust.
4. Ask a first-time user to complete the flow without coaching. Record the
   device models and the first instruction they found confusing.
