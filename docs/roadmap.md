# Implementation roadmap

This is the canonical milestone order. Keep README, architecture, protocol and UI
notes consistent with implemented behavior. Commit each milestone separately.

## Next milestone: everyday usability

Start with the first time two people add each other on Android. Both people
choose **Add contact**. SkyChat selects the NFC roles automatically. After one NFC
tap, both people can read the same four words apart and decide independently
whether to save. Both Android phones need the updated pairing flow.

The first slice is implemented and awaits a two-phone trial. Ask two people to
pair using only the on-screen instructions. Repeat with both starting at the same time and several seconds apart,
with one person cancelling, and with an interrupted tap. Check after restart
that each phone kept exactly the contacts its owner saved. Record where either
person needed help.

Use the same approach next for joining a first group and recovering a dropped
connection. Have a new user join a public group, send a message, then return
after losing the connection. Prioritize the first point where they get stuck.
Track the device results alongside the existing connectivity and calling work.

## Requested contacts and calling track

The detailed plan is [contacts-and-calls.md](contacts-and-calls.md). The next order
for this track is C0 connection reliability, C1 local BLE/audio feasibility, C2
authenticated identity plus durable NFC contacts, C3 full-duplex calls inside a
group, C4 BLE call invitations plus temporary Wi-Fi Direct setup, C5 background
calling, and C6 group push-to-talk. Each milestone is a separate commit without
co-author trailers. C0 recovery hardening is
implemented. C1 now has an isolated [BLE/audio lab](transport-lab.md) with automated
checks. Short OPPO-host/MI-9-client audio and audible conversation are confirmed;
longer/router-free and client-client tests remain open. C2 protected contacts/NFC
and C3 foreground host-client calling are implemented with automated coverage.
Integrated NFC/call hardware acceptance, the C0 matrix and C4-C6 remain open.

This expands the security, storage and background milestones below: contact
authentication and persistence precede calling, while full chat-history storage
remains separately scoped. NFC pairing never grants membership of an existing
private group. Bluetooth is proposed for ringing before a Wi-Fi connection exists;
audio remains local Wi-Fi Direct. Huawei joining OPPO is user-confirmed working
on the latest attempt; the earlier failure in
[discovery-join-recovery.md](discovery-join-recovery.md) is historical. Record the
remaining C0 matrix separately from the C1 BLE/media experiment results.

Next acceptance slice: install the integrated build, verify mutual NFC contacts
and persistence, then calls in both host/client directions without a router. See the
[integration sequence](contacts-and-calls.md#integration-sequence-after-the-successful-audio-trial-2026-11-08).
The first Messenger calls reuse an existing group in the foreground (C3); BLE
ringing and call-owned group setup belong to C4. Continue the relevant physical
checks and commit every completed slice separately. C4 requires BLE/GATT role and
coexistence validation plus its private discovery/credential-channel design first.

## 1. Align documentation (complete)

Record the existing Android Wi-Fi Direct, QR/NFC invitation and TCP chat features;
remove obsolete claims that chat is missing. The original iOS capability stub
now has an [NFC client prototype](ios-prototype.md); iOS compilation and physical
interoperability remain acceptance gates.

## 2. Reliable session recovery (implemented; hardware validation outstanding)

Goal: a temporary client interruption must not erase conversation history or
duplicate a message whose host confirmation was lost.

- Extract a session controller from HomeScreen. Keep history, draft and outgoing
  message state independent of chat-screen and socket lifetimes.
- Distinguish reconnecting to an existing group from explicitly starting/joining
  a new conversation. Keep stable participant identity within a resumed session.
- Retain message request IDs on retry. The host must acknowledge previously
  accepted requests again without broadcasting a second message.
- Add a versioned resume handshake, ordered bounded replay of missed messages,
  and an explicit warning when retained history cannot fill the entire gap.
- Show pending, host-confirmed and failed states. Keep uncertain sends available
  for explicit retry; do not silently send them into a different group.
- Host departure ends the session. No host migration, disk persistence,
  background guarantee or recipient delivery/read receipts in this milestone.

Automated acceptance: three-party chat, interrupted client, messages while absent,
resume with the same identity, ordered replay without duplicates, lost confirmation
and retry, bounded-history overflow, changed/ended host session, cancellation and
draft preservation across navigation. Existing invitation/connection tests pass.

Implemented in ChatSessionController and chat protocol v2. Automated tests include
a TCP proxy that cuts the sender's connection after host acceptance, bounded
replay/acceptance expiry, native snapshot recovery and stale-operation cancellation.
Recovery is automatic on a restored native connection; TCP-only failures use
Retry chat. Uncertain message sends require explicit Retry message.

Hardware acceptance (outstanding): run wifi-direct-testing.md, chat-protocol.md and
nfc-testing.md on two/three phones. Include range loss and return, mobile data
enabled, and host departure. Record phone models, Android versions and outcomes.
Automated loopback tests do not establish physical-radio interoperability.

## 3. Authenticated encryption

Private contact-authenticated TLS 1.3, anonymous group advertisements, explicit
host approval and identity-bound resume are implemented with automated coverage.
See [private group security](private-group-security.md). Physical Android acceptance
remains open. Public chat and group end-to-end encryption remain separate work.
The NFC-token milestones below describe the preceding implementation.

Membership/discovery follow-up implemented (hardware verification pending): remembered private rejoin, host removal
with resume revocation/admission rotation, and bounded service discovery recovery.
See [private-membership.md](private-membership.md) for scope and acceptance.

Requested delivery milestone (implemented; hardware validation outstanding): one check for host acceptance, two
for receipt by at least one other client, three for all recipients (including the host) targeted when the
host accepted the message. See [delivery-receipts.md](delivery-receipts.md) for
receipt semantics, protocol v3 and validation. These are not read receipts.

Preceding usability/admission milestone (implemented): deliberate participant
leave/rejoin now retains history; successful sends use a small checkmark instead
of repeated Host confirmed text. Public groups advertise through app-specific
DNS-SD; private groups use NFC-only admission with no QR fallback or public
advertisement. See group-modes.md. These changes do not implement encryption.

Define participant admission, host trust, invitation authentication and key
lifecycle before selecting/implementing a reviewed protocol. Wi-Fi passwords,
display names and resume tokens alone do not provide authenticated encryption.

## 4. Durable storage

Persist identity, history and outgoing state with an explicit retention/deletion
policy and storage-security design. Verify process restart and crash recovery.

## 5. Background operation

Implement and validate Android lifecycle/notification behavior. Public service
discovery is implemented; verify it across physical phone models and refine
recovery based on observed OEM behavior.

## Later / feasibility tracks

Validate Android-to-iPhone networking on physical devices with macOS/Xcode before
promising iOS support; bring this check forward if cross-platform use is required.
Host migration and multi-hop are separate protocol milestones after single-host
reliability. Localization and additional UI polish follow demonstrated needs.
