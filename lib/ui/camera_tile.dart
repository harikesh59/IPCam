import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:media_kit/media_kit.dart';

import '../models/camera.dart';
import '../services/camera_session.dart';
import 'theme.dart';
import '../services/capture_store.dart';
import 'controls_dialog.dart';
import 'diagnostics_dialog.dart';

class CameraTile extends StatelessWidget {
  const CameraTile({
    super.key,
    required this.session,
    required this.onSelectProfile,
    required this.onEdit,
    required this.onRemove,
    required this.onFocus,
    this.focused = false,
    this.dragHandle,
    this.onMove,
  });
  final CameraSession session;
  final ValueChanged<String> onSelectProfile;
  final VoidCallback onEdit, onRemove, onFocus;
  final bool focused;
  final Widget? dragHandle;
  final ValueChanged<int>? onMove;
  Camera get camera => session.camera;
  Player get _player => session.player;
  VideoController get _video => session.video;
  bool get _muted => session.muted;
  bool get _playing => session.isLive;
  bool get _buffering => session.buffering;
  String? get _error => session.error;
  Future<void> _connect() => session.retryNow();

  Future<void> _capture(BuildContext context, String action) async {
    try {
      if (action == 'snapshot') {
        await session.snapshot();
      } else if (session.recording) {
        await session.stopRecording();
      } else {
        await session.startRecording();
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              action == 'snapshot'
                  ? 'Snapshot saved locally. Open Local captures to find it.'
                  : session.recording
                  ? 'Recording started. Use Stop to save the clip.'
                  : 'Recording saved locally.',
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is CaptureException ? error.message : 'Capture failed. Check local storage and camera connection.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: session,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: line),
    ),
    child: Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: const Color(0xFF080A0B),
                child: Video(
                  controller: _video,
                  controls: NoVideoControls,
                  wakelock: false,
                ),
              ),
              if (!_playing || _error != null)
                ColoredBox(
                  color: const Color(0xFF111719),
                  child: Center(
                    child: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_error == null)
                              const SizedBox(
                                width: 25,
                                height: 25,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              const Icon(
                                Icons.videocam_off_outlined,
                                size: 30,
                                color: muted,
                              ),
                            const SizedBox(height: 14),
                            Text(
                              _error ?? 'Connecting to camera…',
                              style: const TextStyle(fontSize: 13),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                session.retryAt == null
                                    ? 'Edit camera details or retry after checking the connection.'
                                    : 'Reconnecting automatically. You can retry now.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: muted, fontSize: 11),
                              ),
                              if (session.lastSeen != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Last seen: ${session.lastSeen!.toLocal().toString().split('.').first}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: muted,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _connect,
                                icon: const Icon(Icons.refresh, size: 15),
                                label: const Text('Retry'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 14,
                left: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .6),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _error != null
                              ? const Color(0xFFDC9A89)
                              : _playing && !_buffering
                              ? accent
                              : muted,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _error != null
                            ? 'OFFLINE'
                            : _playing && !_buffering
                            ? 'LIVE'
                            : 'CONNECTING',
                        style: const TextStyle(
                          fontSize: 9,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (session.recording)
                Positioned(
                  top: 12,
                  left: 110,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF9C3A35),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: session.recordingBusy
                        ? null
                        : () => _capture(context, 'record'),
                    icon: const Icon(Icons.stop, size: 14),
                    label: Text(
                      session.recordingSince == null
                          ? 'Starting…'
                          : 'REC · Stop',
                    ),
                  ),
                ),
              if (_playing && _buffering)
                const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: IconButton.filledTonal(
                  tooltip: focused ? 'Return to grid' : 'Focus camera',
                  onPressed: onFocus,
                  icon: Icon(
                    focused ? Icons.fullscreen_exit : Icons.fullscreen,
                    size: 19,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: .4),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              ?dragHandle,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      camera.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      camera.host,
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Select resolution',
                initialValue: camera.autoQuality
                    ? 'auto'
                    : camera.selectedToken,
                onSelected: session.recording || session.recordingBusy
                    ? null
                    : onSelectProfile,
                itemBuilder: (_) => [
                  if (!camera.isDirect)
                    const PopupMenuItem(
                      value: 'auto',
                      child: Text('Auto · grid low, focus main'),
                    ),
                  for (final profile in camera.profiles)
                    PopupMenuItem(
                      value: profile.token,
                      child: Text('${profile.label} · ${profile.name}'),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      StreamBuilder<int?>(
                        stream: _player.stream.height,
                        initialData: _player.state.height,
                        builder: (_, snapshot) => Text(
                          snapshot.data == null
                              ? 'Stream'
                              : '${snapshot.data}p',
                          style: const TextStyle(fontSize: 11, color: muted),
                        ),
                      ),
                      const Icon(Icons.expand_more, size: 14, color: muted),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: _muted ? 'Enable audio' : 'Mute audio',
                onPressed: () async {
                  await session.setMuted(!_muted);
                },
                icon: Icon(
                  _muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                  size: 17,
                  color: muted,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Camera options',
                icon: const Icon(Icons.more_horiz, size: 19, color: muted),
                onSelected: (value) {
                  if (value == 'earlier' || value == 'later') {
                    onMove?.call(value == 'earlier' ? -1 : 1);
                  } else if (value == 'edit') {
                    onEdit();
                  } else if (value == 'remove') {
                    onRemove();
                  } else if (value == 'diagnostics') {
                    showDialog<void>(
                      context: context,
                      builder: (_) => DiagnosticsDialog(session: session),
                    );
                  } else if (value == 'controls') {
                    showDialog<void>(
                      context: context,
                      builder: (_) => ControlsDialog(camera: camera),
                    );
                  } else {
                    _capture(context, value);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'snapshot',
                    enabled: _playing && !_buffering,
                    child: const Text('Save snapshot'),
                  ),
                  PopupMenuItem(
                    value: 'record',
                    enabled:
                        !session.recordingBusy &&
                        (session.recording || (_playing && !_buffering)),
                    child: Text(
                      session.recording ? 'Stop recording' : 'Start recording',
                    ),
                  ),
                  if (!camera.isDirect)
                    const PopupMenuItem(
                      value: 'controls',
                      child: Text('Camera controls'),
                    ),
                  const PopupMenuItem(
                    value: 'diagnostics',
                    child: Text('Connection diagnostics'),
                  ),
                  if (onMove != null) ...[
                    const PopupMenuItem(
                      value: 'earlier',
                      child: Text('Move earlier'),
                    ),
                    const PopupMenuItem(
                      value: 'later',
                      child: Text('Move later'),
                    ),
                  ],
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit camera'),
                  ),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove camera'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
