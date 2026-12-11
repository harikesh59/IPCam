import 'dart:io';

import 'package:flutter/material.dart';

import '../services/discovery.dart';
import 'theme.dart';

class DiscoveryChoice {
  const DiscoveryChoice([this.camera]);
  final DiscoveredCamera? camera;
}

class DiscoveryDialog extends StatefulWidget {
  const DiscoveryDialog({
    super.key,
    this.discoveryFactory = CameraDiscovery.new,
  });
  final CameraDiscovery Function() discoveryFactory;
  @override
  State<DiscoveryDialog> createState() => _DiscoveryDialogState();
}

class _DiscoveryDialogState extends State<DiscoveryDialog> {
  CameraDiscovery? _discovery;
  final _cameras = <DiscoveredCamera>[];
  bool _scanning = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  @override
  void dispose() {
    _discovery?.cancel();
    super.dispose();
  }

  Future<void> _scan() async {
    _discovery?.cancel();
    final discovery = widget.discoveryFactory();
    _discovery = discovery;
    setState(() {
      _scanning = true;
      _error = null;
      _cameras.clear();
    });
    try {
      await discovery.scan(
        onFound: (camera) {
          if (mounted) setState(() => _cameras.add(camera));
        },
      );
    } catch (error) {
      if (mounted) {
        final denied =
            error is SocketException &&
            [1, 13].contains(error.osError?.errorCode);
        setState(
          () => _error = denied
              ? 'Local discovery is blocked. Allow IPCam in your device’s Local Network privacy settings, then try again. On iOS, automatic discovery also requires a build signed with Apple’s multicast entitlement.'
              : 'Could not reach your local network. Check your Wi-Fi or Ethernet connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 600,
        maxHeight: MediaQuery.sizeOf(context).height - 80,
      ),
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 600 ? 16 : 28,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.radar, color: accent),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Find your cameras',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'Close discovery',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Looking for ONVIF cameras on your local network.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 24),
            if (_scanning) const LinearProgressIndicator(minHeight: 2),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFFFB4A4)),
                        ),
                      ),
                    if (_cameras.isEmpty && _error == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 45),
                        child: Column(
                          children: [
                            Icon(
                              _scanning
                                  ? Icons.wifi_find
                                  : Icons.videocam_off_outlined,
                              size: 40,
                              color: muted,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              _scanning
                                  ? 'Searching nearby…'
                                  : 'No cameras found yet',
                              style: const TextStyle(fontSize: 17),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Keep this device and your cameras on the same network.\nEnable ONVIF in your camera settings, or add its address.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    for (final camera in _cameras)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Material(
                          color: canvas,
                          borderRadius: BorderRadius.circular(12),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: line),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            leading: const Icon(
                              Icons.videocam_outlined,
                              color: accent,
                            ),
                            title: Text(
                              camera.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              [
                                camera.endpoint.host,
                                if (camera.model.isNotEmpty) camera.model,
                              ].join(' · '),
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                            trailing: const Icon(Icons.arrow_forward, size: 18),
                            onTap: () =>
                                Navigator.pop(context, DiscoveryChoice(camera)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () =>
                      Navigator.pop(context, const DiscoveryChoice()),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add by address'),
                ),
                TextButton.icon(
                  onPressed: _scanning ? null : _scan,
                  icon: const Icon(Icons.refresh, size: 17),
                  label: Text(_scanning ? 'Scanning…' : 'Scan again'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
