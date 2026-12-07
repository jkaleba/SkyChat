# Visual verification

The Stitch import contains 17 HTML exports with embedded Tailwind configuration.
It came without separate screenshots, images, or a design specification. The
`reference-*.png` files are renders of those exports in Chromium at 412 × 884 CSS
pixels. The `flutter-*.png` files are renders of the native Flutter widgets at
412 × 884 logical pixels with deterministic data and bundled fonts.

See the [light comparison](comparison-light.png) and
[dark comparison](comparison-dark.png) for the side-by-side layouts.

| Stitch export | Flutter capture | Application surface |
| --- | --- | --- |
| Groups dashboard | `flutter-groups-{light,dark}.png` | Groups home and saved conversation previews |
| Create group | `flutter-create-{light,dark}.png` | Group visibility and creation |
| Join nearby | `flutter-nearby-{light,dark}.png` | Discovery results and QR/NFC entry |
| Group conversation | `flutter-chat-{light,dark}.png` | Message thread, delivery state and composer |
| Group details | `flutter-details-{light,dark}.png` | Connection status and participants |
| Contacts | `flutter-contacts-{light,dark}.png` | Contact list, search and pairing entry |
| NFC pairing | `flutter-pairing-{light,dark}.png` | One-tap contact pairing |
| Calls | `flutter-calls-{light,dark}.png` | Recent calls |
| Active call | `flutter-active-{light,dark}.png` | Foreground voice controls |

Extra captures show onboarding, saved conversations, incoming and outgoing
calls, NFC invitations, an empty dashboard and a connection error. The QR
scanner uses the native camera and is exercised by existing invitation tests.

## Review notes

The light and dark comparisons use the same typefaces, sky palette, main
horizontal spacing, pill shapes and floating navigation. The Flutter chat
retains a newest-first scroll position and accessible delivery details. The
app's verified-contact and connection state drive the available controls.
A group title input, unread badge and guest admission control from the exports
have no corresponding data or operation in the current app. The Flutter
layouts use existing group labels, invitation capabilities and archive content.
The details captures use a client fixture. Invite controls appear for a
connected host, and leaving uses the existing disconnect flow.

The exports specify CSS gradients, rounded translucent components and radar
rings. The Flutter approximation uses local gradients, borders, a clipped
backdrop blur on floating surfaces, and Material icon equivalents. It has no
optical displacement shader. Typography and spacing also respond to system text
scaling and safe areas.

## Android emulator

The `device/` directory contains the 16 preview states captured on the
412 × 884 Android 37 emulator in light appearance. The widget captures include
both appearances and omit the system bars for direct comparison with Stitch.
The device test revealed poor status-bar contrast in light appearance. The final
app chooses the system-bar icon style from its current theme.

The debug APK and preview APK both built. iOS compilation and physical-device
NFC, Wi-Fi Direct, and cross-platform transport were outside this Windows
emulator verification.

## Reproduce

Run the app or the development preview from the feature worktree.

```powershell
flutter run
flutter run -t tools/ui_preview.dart
```

Choose a screen in the preview menu. For **Create group** and **Join nearby**,
open the corresponding action on the Groups screen. For **Group details**,
open the info button in the chat header. Toggle appearance in the preview
menu. Preview adapters keep data in memory and inject discovery, contact,
message and call state without a peer device.

Run the 32 preview widget cases, refresh the snapshots, or verify the Groups,
Chat and NFC pixel goldens on the reference renderer.

```powershell
flutter test test/stitch_preview_test.dart
flutter test test/stitch_preview_test.dart --dart-define=STITCH_CAPTURE=true
flutter test test/stitch_preview_test.dart --dart-define=STITCH_GOLDENS=true
```

The optional reference capture script uses Edge and Python's
`websocket-client`. Rendering the original HTML requests its external Tailwind
and font URLs. The installed Flutter app uses bundled fonts and renders offline.
