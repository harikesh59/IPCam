import 'package:flutter/material.dart';

import '../services/camera_session.dart';
import '../services/diagnostics.dart';
import 'theme.dart';

class DiagnosticsDialog extends StatefulWidget {
  const DiagnosticsDialog({super.key, required this.session});
  final CameraSession session;
  @override
  State<DiagnosticsDialog> createState() => _DiagnosticsDialogState();
}

class _DiagnosticsDialogState extends State<DiagnosticsDialog> {
  List<DiagnosticCheck>? _checks;
  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _checks = null);
    final checks = await diagnoseCamera(
      widget.session.camera.select(widget.session.activeProfile.token),
    );
    if (mounted) setState(() => _checks = checks);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.session.camera.name} · Diagnostics'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.session.camera.host,
              style: const TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (_checks == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final check in _checks!)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    check.passed
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    color: check.passed ? accent : const Color(0xFFFFB4A4),
                    size: 21,
                  ),
                  title: Text(
                    check.title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    check.message,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ),
            AnimatedBuilder(
              animation: widget.session,
              builder: (_, child) {
                final session = widget.session;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    session.isLive
                        ? Icons.check_circle_outline
                        : Icons.videocam_off_outlined,
                    color: session.isLive ? accent : muted,
                    size: 21,
                  ),
                  title: Text(
                    session.isLive ? 'Video decoding' : 'Playback',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    session.isLive
                        ? 'Receiving ${session.player.state.width ?? '—'} × ${session.player.state.height ?? '—'} video.'
                        : session.error ?? 'Waiting for decoded video. A reachable network port alone does not confirm playback.',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _checks == null ? null : _run,
        child: const Text('Run again'),
      ),
      TextButton(
        onPressed: () => widget.session.retryNow(),
        child: const Text('Reconnect'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  );
}
