import 'package:flutter/material.dart';

import '../models/camera.dart';
import '../services/discovery.dart';
import '../services/local_network.dart';
import '../services/onvif_client.dart';
import 'theme.dart';

class CameraEditor extends StatefulWidget {
  const CameraEditor({
    super.key,
    this.discovered,
    this.camera,
    required this.onSave,
  });
  final DiscoveredCamera? discovered;
  final Camera? camera;
  final Future<void> Function(Camera) onSave;
  @override
  State<CameraEditor> createState() => _CameraEditorState();
}

class _CameraEditorState extends State<CameraEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _group;
  late final TextEditingController _endpoint;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late List<CameraProfile> _profiles;
  String? _selected;
  String? _error;
  bool _busy = false;
  bool _direct = false;
  bool _showPassword = false;
  late bool _autoQuality;

  @override
  void initState() {
    super.initState();
    final camera = widget.camera;
    _direct = camera?.isDirect ?? false;
    _autoQuality = camera?.autoQuality ?? true;
    _group = TextEditingController(text: camera?.group ?? '');
    _name = TextEditingController(
      text: camera?.name ?? widget.discovered?.name ?? '',
    );
    _endpoint = TextEditingController(
      text: camera?.endpoint ?? widget.discovered?.endpoint.toString() ?? '',
    );
    _username = TextEditingController(text: camera?.username ?? '');
    _password = TextEditingController(text: camera?.password ?? '');
    _profiles = camera?.profiles ?? [];
    _selected = camera?.selectedToken;
  }

  @override
  void dispose() {
    for (final controller in [_name, _group, _endpoint, _username, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _invalidate(String _) => setState(() {
    _profiles = [];
    _selected = null;
    _error = null;
  });

  Uri _uri() {
    var value = _endpoint.text.trim();
    if (!value.contains('://')) value = '${_direct ? 'rtsp' : 'http'}://$value';
    var uri = localCameraUri(value, allowRtsp: _direct);
    if (_direct && uri.scheme != 'rtsp') {
      throw const FormatException('Enter an rtsp:// camera address.');
    }
    if (uri.userInfo.isNotEmpty) {
      throw const FormatException(
        'Enter credentials in the username and password fields below.',
      );
    }
    if (!_direct && (uri.path.isEmpty || uri.path == '/')) {
      uri = uri.replace(path: '/onvif/device_service');
    }
    return uri;
  }

  Future<void> _read() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profiles = await OnvifClient().profiles(
        _uri().toString(),
        _username.text.trim(),
        _password.text,
      );
      if (mounted) {
        setState(() {
          _profiles = profiles;
          _selected = profiles.first.token;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is FormatException
              ? error.message
              : error.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profiles = _direct
          ? [const CameraProfile(token: 'direct', name: 'Camera default')]
          : _profiles;
      await widget.onSave(
        Camera(
          id:
              widget.camera?.id ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          name: _name.text.trim(),
          endpoint: _uri().toString(),
          username: _username.text.trim(),
          password: _password.text,
          deviceId: widget.camera?.deviceId ?? widget.discovered?.deviceId,
          lastSeen: widget.camera?.lastSeen,
          autoQuality: _autoQuality,
          group: _group.text.trim(),
          profiles: profiles,
          selectedToken: _direct ? 'direct' : _selected!,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'Could not save this camera securely. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height - 64,
        ),
        child: SingleChildScrollView(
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
                    Expanded(
                      child: Text(
                        widget.camera == null
                            ? 'Make it your camera'
                            : 'Camera settings',
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close settings',
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'A name you know. A view that works for you.',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 24),
                Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: _name,
                        enabled: !_busy,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Camera name',
                          hintText: 'e.g. Front door',
                        ),
                        maxLength: 60,
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Give your camera a name.'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _group,
                        enabled: !_busy,
                        maxLength: 40,
                        decoration: const InputDecoration(
                          labelText: 'Group (optional)',
                          hintText: 'Outside, Ground floor, Office',
                        ),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('ONVIF'),
                            icon: Icon(Icons.radar, size: 16),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('RTSP'),
                            icon: Icon(Icons.link, size: 16),
                          ),
                        ],
                        selected: {_direct},
                        onSelectionChanged: _busy
                            ? null
                            : (value) {
                                setState(() {
                                  _direct = value.first;
                                  _endpoint.clear();
                                  _profiles = [];
                                  _selected = null;
                                  _error = null;
                                });
                              },
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _endpoint,
                        enabled: !_busy,
                        onChanged: _invalidate,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: _direct
                              ? 'Local stream URL'
                              : 'Local camera address',
                          hintText: _direct
                              ? 'rtsp://192.168.1.20:554/stream1'
                              : '192.168.1.20:80',
                        ),
                        validator: (_) {
                          try {
                            _uri();
                            return null;
                          } on FormatException catch (e) {
                            return e.message;
                          }
                        },
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'CAMERA CREDENTIALS',
                        style: TextStyle(
                          fontSize: 10,
                          color: muted,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Only if your camera requires them. Stored on this device.',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _username,
                        enabled: !_busy,
                        onChanged: _invalidate,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'Username (optional)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        onChanged: _invalidate,
                        obscureText: !_showPassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: 'Password (optional)',
                          suffixIcon: IconButton(
                            tooltip: _showPassword
                                ? 'Hide password'
                                : 'Show password',
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (_direct)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: canvas,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline, size: 18, color: muted),
                              SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'A direct stream uses the resolution set on your camera. Use ONVIF to discover and choose available resolutions.',
                                  style: TextStyle(color: muted, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'STREAM RESOLUTION',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: muted,
                                  letterSpacing: 1.2,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (_profiles.isNotEmpty)
                              TextButton(
                                onPressed: _busy ? null : _read,
                                child: const Text('Refresh'),
                              ),
                          ],
                        ),
                        if (_profiles.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              _busy ? 'Reading available camera profiles…' : 'Connect to see the profiles and resolutions reported by this camera.',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        if (_profiles.isNotEmpty)
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Automatic stream quality',
                              style: TextStyle(fontSize: 13),
                            ),
                            subtitle: const Text(
                              'Low in grids; main in focus view.',
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                            value: _autoQuality,
                            onChanged: _busy
                                ? null
                                : (value) =>
                                      setState(() => _autoQuality = value),
                          ),
                        for (final profile in _profiles)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Semantics(
                              selected: _selected == profile.token,
                              child: Material(
                                color: _selected == profile.token
                                    ? accent.withValues(alpha: .07)
                                    : canvas,
                                borderRadius: BorderRadius.circular(10),
                                child: ListTile(
                                  dense: true,
                                  enabled: !_busy,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                      color: _selected == profile.token
                                          ? accent.withValues(alpha: .5)
                                          : line,
                                    ),
                                  ),
                                  leading: Icon(
                                    _selected == profile.token
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_off,
                                    color: _selected == profile.token
                                        ? accent
                                        : muted,
                                    size: 19,
                                  ),
                                  title: Text(
                                    profile.label,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  subtitle: Text(
                                    profile.name,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: muted,
                                    ),
                                  ),
                                  onTap: () => setState(() {
                                    _selected = profile.token;
                                    _autoQuality = false;
                                  }),
                                ),
                              ),
                            ),
                          ),
                      ],
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 18),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: Color(0xFFFFB4A4),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    if (MediaQuery.sizeOf(context).width >= 600)
                      const LocalBadge(compact: true),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : (!_direct && _profiles.isEmpty ? _read : _save),
                      icon: _busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              !_direct && _profiles.isEmpty
                                  ? Icons.link
                                  : Icons.check,
                              size: 17,
                            ),
                      label: Text(
                        _busy
                            ? 'Please wait…'
                            : !_direct && _profiles.isEmpty
                            ? 'Read resolutions'
                            : widget.camera == null
                            ? 'Add camera'
                            : 'Save changes',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
