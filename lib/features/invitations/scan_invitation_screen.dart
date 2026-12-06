import 'package:flutter/material.dart';
import '../../design_system/sky_glass.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:offline_connectivity/offline_connectivity.dart';

class ScanInvitationScreen extends StatefulWidget {
  const ScanInvitationScreen({super.key});
  @override
  State<ScanInvitationScreen> createState() => _ScanInvitationScreenState();
}

class _ScanInvitationScreenState extends State<ScanInvitationScreen> {
  bool _handled = false;
  String? _error;

  void _onDetect(BarcodeCapture capture) {
    if (_handled || !mounted) return;
    for (final barcode in capture.barcodes) {
      if (barcode.format != BarcodeFormat.qrCode || barcode.rawValue == null) {
        continue;
      }
      try {
        final invitation = GroupInvitation.parse(barcode.rawValue!);
        if (invitation.privateGroup) {
          setState(
            () => _error =
                'Private groups require an NFC tap. QR invitations are for public groups.',
          );
          return;
        }
        _handled = true;
        Navigator.of(context).pop(invitation);
        return;
      } on FormatException {
        setState(() {
          _error =
              'Not a supported group invitation. Scan the QR shown by the host app.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SkyScaffold(
    appBar: SkyAppBar(title: const Text('Scan group invitation')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      // The widget owns its controller and handles pause/resume/disposal.
                      onDetect: _onDetect,
                      onDetectError: (error, stack) {
                        if (mounted) {
                          setState(() {
                            _error =
                                'Could not read the code. Adjust the camera and try again.';
                          });
                        }
                      },
                      errorBuilder: (context, error) => const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: SkyEmptyState(
                            'Camera unavailable. Allow camera access in app settings, then reopen the scanner.',
                            icon: Icons.no_photography_outlined,
                          ),
                        ),
                      ),
                    ),
                    const IgnorePointer(
                      child: Center(
                        child: FractionallySizedBox(
                          widthFactor: .68,
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.fromBorderSide(
                                  BorderSide(color: Colors.white54, width: 2),
                                ),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(24),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _error ??
                  'Point the camera at the group QR code on the host phone.',
            ),
          ),
        ],
      ),
    ),
  );
}
