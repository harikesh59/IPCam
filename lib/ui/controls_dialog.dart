import 'package:flutter/material.dart';

import '../models/camera.dart';
import '../models/camera_controls.dart';
import '../services/onvif_client.dart';
import 'theme.dart';

class ControlsDialog extends StatefulWidget {
  const ControlsDialog({super.key, required this.camera});
  final Camera camera;
  @override
  State<ControlsDialog> createState() => _ControlsDialogState();
}

class _ControlsDialogState extends State<ControlsDialog> {
  final _client = OnvifClient();
  CameraControls? _controls;
  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final controls = await _client.controls(widget.camera);
      if (mounted) setState(() => _controls = controls);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not read camera controls. Check camera permissions.',
        );
      }
    }
  }

  Future<void> _command(Future<void> Function() command) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await command();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The camera could not complete that command.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _direction(String label, IconData icon, double x, double y) =>
      IconButton.outlined(
        tooltip: label,
        onPressed: !_busy && (_controls?.panTilt ?? false)
            ? () => _command(() => _client.move(widget.camera, x: x, y: y))
            : null,
        icon: Icon(icon),
      );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: Text('${widget.camera.name} · Controls'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_controls == null && _error == null)
              const CircularProgressIndicator()
            else ...[
              const Text(
                'Each tap moves the camera a short step.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 18),
              _direction('Tilt up', Icons.arrow_upward, 0, 1),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _direction('Pan left', Icons.arrow_back, -1, 0),
                  const SizedBox(width: 48),
                  _direction('Pan right', Icons.arrow_forward, 1, 0),
                ],
              ),
              _direction('Tilt down', Icons.arrow_downward, 0, -1),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.outlined(
                    tooltip: 'Zoom out',
                    onPressed: !_busy && (_controls?.zoom ?? false)
                        ? () => _command(
                            () => _client.move(widget.camera, zoom: -1),
                          )
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 12),
                  IconButton.outlined(
                    tooltip: 'Zoom in',
                    onPressed: !_busy && (_controls?.zoom ?? false)
                        ? () => _command(
                            () => _client.move(widget.camera, zoom: 1),
                          )
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              if (_controls != null && !_controls!.panTilt && !_controls!.zoom)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'This profile does not advertise supported movement controls.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              if (_controls?.presets.isNotEmpty ?? false)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: DropdownButton<String>(
                    hint: const Text('Go to a preset'),
                    isExpanded: true,
                    items: [
                      for (final preset in _controls!.presets)
                        DropdownMenuItem(
                          value: preset.token,
                          child: Text(preset.name),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (token) {
                            if (token != null) {
                              _command(
                                () => _client.preset(widget.camera, token),
                              );
                            }
                          },
                  ),
                ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFFFB4A4)),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
