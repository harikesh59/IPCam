import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/camera_session.dart';
import '../services/discovery.dart';

import '../models/camera.dart';
import '../models/view_settings.dart';
import '../services/layout.dart';
import '../services/capture_store.dart';
import '../services/desktop.dart';
import '../services/groups.dart';

import 'package:flutter/services.dart';

import 'captures_dialog.dart';
import '../services/camera_repository.dart';
import 'camera_editor.dart';
import 'camera_tile.dart';
import 'discovery_dialog.dart';
import 'theme.dart';

class CameraHome extends StatefulWidget {
  const CameraHome({super.key, required this.repository});
  final CameraRepository repository;
  @override
  State<CameraHome> createState() => _CameraHomeState();
}

class _CameraHomeState extends State<CameraHome> {
  final _initialFocus = FocusNode(debugLabel: 'Local captures');
  AppLifecycleListener? _lifecycle;
  Future<void> _lifecycleWork = Future<void>.value();
  List<Camera> _cameras = [];
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _focused;
  String? _group;
  int _columns = 2;
  ViewSettings _settings = const ViewSettings();
  final _captures = CaptureStore();
  bool _monitoring = false;
  Future<void> _settingsWrites = Future<void>.value();
  final _sessions = <String, CameraSession>{};
  Future<void> _writes = Future<void>.value();
  Future<void>? _rediscovery;
  DateTime? _lastDiscovery;

  void _setFocus(String? id) {
    setState(() => _focused = id);
    _quality();
  }

  void _quality() {
    for (final session in _sessions.values) {
      session.setView(
        focused: session.camera.id == _focused,
        multiple: _cameras.length > 1,
      );
    }
  }

  void _syncSessions() {
    for (final id in _sessions.keys.toList()) {
      if (!_cameras.any((camera) => camera.id == id)) {
        unawaited(_sessions.remove(id)!.close());
      }
    }
    for (final camera in _cameras) {
      final session = _sessions[camera.id];
      if (session != null) {
        session.update(camera);
        continue;
      }
      _sessions[camera.id] = CameraSession(
        camera,
        onSeen: (seen) => unawaited(_rememberSeen(camera.id, seen)),
        onRediscover: () => unawaited(_rediscover()),
        captures: _captures,
        onNotice: (message) {
          if (mounted) _notice(message);
        },
      );
    }
    _quality();
  }

  Future<void> _updateSettings(ViewSettings Function(ViewSettings) change) {
    final result = _settingsWrites.then((_) async {
      final settings = change(_settings);
      await widget.repository.saveSettings(settings);
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _columns = settings.columns;
        _captures.limitBytes = settings.captureLimitMb * 1024 * 1024;
      });
    });
    _settingsWrites = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> _layout(int columns) async {
    try {
      await _updateSettings((settings) => settings.copyWith(columns: columns));
    } catch (_) {
      if (mounted) _notice('Could not save this layout.');
    }
  }

  Future<void> _showCaptures() => showDialog<void>(
    context: context,
    builder: (_) => CapturesDialog(
      store: _captures,
      settings: _settings,
      onLimit: (limit) => _updateSettings(
        (settings) => settings.copyWith(captureLimitMb: limit),
      ),
    ),
  );

  Future<void> _monitor(bool value) async {
    try {
      await Desktop.setFullscreen(value);
      if (mounted) setState(() => _monitoring = value);
    } catch (_) {
      if (mounted) _notice('Full screen is unavailable.');
    }
  }

  Future<void> _awake() async {
    final next = !_settings.keepAwake;
    try {
      await Desktop.setKeepAwake(next);
      try {
        await _updateSettings((settings) => settings.copyWith(keepAwake: next));
      } catch (_) {
        await Desktop.setKeepAwake(!next);
        rethrow;
      }
    } catch (_) {
      if (mounted) _notice('Could not change the display sleep setting.');
    }
  }

  void _filter(String? group) {
    setState(() {
      _group = group;
      _focused = null;
    });
    _quality();
  }

  Future<void> _editGroup(String group) async {
    var name = group;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit group'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              initialValue: group,
              onChanged: (value) => name = value,
              maxLength: 40,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Group name'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ungrouping keeps all cameras in your library.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Ungroup cameras'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _mutate((cameras) => renameGroup(cameras, group, result));
      if (mounted && result.isNotEmpty) {
        _filter(canonicalGroup(result, _cameras));
      }
    } catch (_) {
      if (mounted) _notice('Could not save this group.');
    }
  }

  Future<void> _reorder(String source, String target) async {
    try {
      await _mutate((cameras) => moveCamera(cameras, source, target));
    } catch (_) {
      if (mounted) _notice('Could not save camera order.');
    }
  }

  Future<void> _rememberSeen(String id, DateTime seen) async {
    try {
      await _mutate(
        (cameras) => [
          for (final item in cameras)
            item.id == id ? item.copyWith(lastSeen: seen) : item,
        ],
      );
    } catch (_) {
      /* Keep playback available if Keychain is temporarily locked. */
    }
  }

  Future<void> _rediscover() {
    if (_rediscovery != null) return _rediscovery!;
    if (_lastDiscovery != null &&
        DateTime.now().difference(_lastDiscovery!) <
            const Duration(seconds: 60)) {
      return Future<void>.value();
    }
    _lastDiscovery = DateTime.now();
    return _rediscovery = (() async {
      try {
        final found = await CameraDiscovery().scan();
        if (!mounted) return;
        final updates = {
          for (final camera in _cameras)
            camera.id: rediscoveredCamera(camera, found),
        };
        if (updates.values.any((value) => value != null)) {
          await _mutate(
            (cameras) => [
              for (final camera in cameras)
                updates[camera.id] == null
                    ? camera
                    : camera.copyWith(
                        endpoint: updates[camera.id]!.endpoint,
                        deviceId: updates[camera.id]!.deviceId,
                      ),
            ],
          );
        }
      } catch (_) {
        /* A later reconnect can retry discovery after network recovery. */
      } finally {
        _rediscovery = null;
      }
    })();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _initialFocus.dispose();
    Desktop.channel.setMethodCallHandler(null);
    for (final session in _sessions.values) {
      unawaited(session.close());
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (Desktop.mobile) {
      _lifecycle = AppLifecycleListener(
        onPause: () => _active(false),
        onResume: () => _active(true),
      );
    }
    Desktop.channel.setMethodCallHandler((call) async {
      if (call.method == 'fullscreenChanged' && mounted) {
        setState(() => _monitoring = call.arguments as bool);
      }
      if (call.method == 'prepareToQuit') {
        await Future.wait(
          _sessions.values.map((session) => session.stopRecording()),
        );
        await Desktop.setKeepAwake(false);
      }
    });
    _load();
  }

  void _active(bool active) {
    _lifecycleWork = _lifecycleWork
        .then((_) async {
          if (!mounted) return;
          final wasRecording = _sessions.values.any(
            (s) => s.recording || s.recordingBusy,
          );
          await Future.wait(_sessions.values.map((s) => s.setActive(active)));
          await Desktop.setKeepAwake(active && _settings.keepAwake);
          if (mounted && !active && wasRecording) {
            _notice(
              'Recording saved. Streaming pauses while IPCam is in the background.',
            );
          }
        })
        .catchError((Object _) {});
  }

  void _back() {
    if (_focused != null) {
      _setFocus(null);
    } else if (_monitoring) {
      _monitor(false);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final cameras = await widget.repository.load();
      final settings = await widget.repository.loadSettings();
      _settings = settings;
      _columns = settings.columns;
      _captures.limitBytes = settings.captureLimitMb * 1024 * 1024;
      if (settings.keepAwake) {
        try {
          await Desktop.setKeepAwake(true);
        } catch (_) {
          if (mounted) _notice('Could not keep the display awake.');
        }
      }
      if (mounted) {
        setState(() => _cameras = cameras);
        _syncSessions();
        unawaited(_rediscover());
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _loadError = 'Your saved cameras could not be opened. Retry to unlock secure storage.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (Desktop.isTV) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _initialFocus.requestFocus();
          });
        }
      }
    }
  }

  Future<void> _mutate(List<Camera> Function(List<Camera>) change) {
    final result = _writes.then((_) async {
      if (!mounted) return;
      setState(() => _saving = true);
      try {
        final cameras = change(_cameras);
        await widget.repository.save(cameras);
        if (!mounted) return;
        setState(() {
          _cameras = cameras;
          if (_group != null &&
              !cameras.any((camera) => camera.group == _group)) {
            _group = null;
          }
          if (!cameras.any((camera) => camera.id == _focused)) _focused = null;
        });
        _syncSessions();
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    });
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _edit([Camera? camera]) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CameraEditor(
      camera: camera,
      onSave: (updated) => _mutate(
        (cameras) => [
          for (final item in cameras)
            if (item.id == updated.id)
              updated.copyWith(
                group: canonicalGroup(updated.group, cameras),
                lastSeen: item.lastSeen,
              )
            else
              item,
          if (camera == null)
            updated.copyWith(group: canonicalGroup(updated.group, cameras)),
        ],
      ),
    ),
  );

  Future<void> _discover() async {
    final result = await showDialog<DiscoveryChoice>(
      context: context,
      builder: (_) => const DiscoveryDialog(),
    );
    if (!mounted || result == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CameraEditor(
        discovered: result.camera,
        onSave: (camera) async {
          await _mutate(
            (cameras) => [
              ...cameras,
              camera.copyWith(group: canonicalGroup(camera.group, cameras)),
            ],
          );
        },
      ),
    );
  }

  Future<void> _select(Camera camera, String token) async {
    try {
      await _mutate(
        (cameras) => [
          for (final item in cameras)
            item.id != camera.id
                ? item
                : token == 'auto'
                ? item.copyWith(autoQuality: true)
                : item.copyWith(selectedToken: token, autoQuality: false),
        ],
      );
    } catch (_) {
      if (mounted) {
        _notice('Could not save the new resolution. Please try again.');
      }
    }
  }

  void _notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _remove(Camera camera) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${camera.name}?'),
        content: const Text(
          'This removes its saved details from this device. You can add it again at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep camera'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _mutate(
        (cameras) => cameras.where((c) => c.id != camera.id).toList(),
      );
    } catch (_) {
      if (mounted) _notice('Could not remove this camera. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () {
        _back();
      },
    },
    child: PopScope(
      canPop: !_monitoring && _focused == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, size) {
                  final wide = size.maxWidth >= 980;
                  if (_monitoring &&
                      !_loading &&
                      _loadError == null &&
                      _cameras.isNotEmpty) {
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: _grid(size.maxWidth - 16),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 12,
                          child: FilledButton.icon(
                            onPressed: () => _monitor(false),
                            icon: const Icon(Icons.fullscreen_exit, size: 16),
                            label: Text(
                              Desktop.mobile ? 'Exit monitoring' : 'Exit · Esc',
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  if (Desktop.isTV) return _television(size);
                  if (size.maxWidth < 600 || size.maxHeight < 500) {
                    return _compact(size);
                  }
                  return Row(
                    children: [
                      if (wide) _sidebar(),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 36 : 24,
                            28,
                            wide ? 36 : 24,
                            20,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (!wide) ...[
                                    const Icon(
                                      Icons.camera_outlined,
                                      size: 24,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 10),
                                    const Text(
                                      'IPCam',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                  ],
                                  const Icon(
                                    Icons.lan_outlined,
                                    size: 14,
                                    color: muted,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'My network',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: muted,
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    tooltip: 'Local captures',
                                    focusNode: _initialFocus,
                                    onPressed: _loading ? null : _showCaptures,
                                    icon: const Icon(
                                      Icons.folder_outlined,
                                      size: 19,
                                      color: muted,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: _settings.keepAwake
                                        ? 'Allow display sleep'
                                        : 'Keep display awake',
                                    onPressed: _awake,
                                    icon: Icon(
                                      _settings.keepAwake
                                          ? Icons.light_mode
                                          : Icons.light_mode_outlined,
                                      size: 18,
                                      color: _settings.keepAwake
                                          ? accent
                                          : muted,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Full-screen monitoring',
                                    onPressed: _cameras.isEmpty
                                        ? null
                                        : () => _monitor(true),
                                    icon: const Icon(
                                      Icons.fullscreen,
                                      size: 20,
                                      color: muted,
                                    ),
                                  ),
                                  LocalBadge(compact: !wide),
                                ],
                              ),
                              const SizedBox(height: 32),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _focused == null
                                              ? 'Live view'
                                              : _cameras
                                                    .firstWhere(
                                                      (c) => c.id == _focused,
                                                    )
                                                    .name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 30,
                                            height: 1.2,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: -.8,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          _cameras.isEmpty
                                              ? 'Your cameras. Your network. Your peace of mind.'
                                              : '${_cameras.length} ${_cameras.length == 1 ? 'camera' : 'cameras'} · Streaming directly on your network',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  FilledButton.icon(
                                    onPressed:
                                        _loading ||
                                            _loadError != null ||
                                            _saving
                                        ? null
                                        : _discover,
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('Add camera'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 28),
                              const Divider(height: 1),
                              const SizedBox(height: 22),
                              Row(
                                children: [
                                  DropdownButton<String>(
                                    value: _group == null
                                        ? 'all'
                                        : _group!.isEmpty
                                        ? 'ungrouped'
                                        : 'group:$_group',
                                    underline: const SizedBox.shrink(),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: muted,
                                    ),
                                    items: [
                                      const DropdownMenuItem(
                                        value: 'all',
                                        child: Text('All cameras'),
                                      ),
                                      if (_cameras.any(
                                        (camera) => camera.group.isEmpty,
                                      ))
                                        const DropdownMenuItem(
                                          value: 'ungrouped',
                                          child: Text('Ungrouped'),
                                        ),
                                      for (final group in cameraGroups(
                                        _cameras,
                                      ))
                                        DropdownMenuItem(
                                          value: 'group:$group',
                                          child: Text(group),
                                        ),
                                    ],
                                    onChanged: (value) => _filter(
                                      value == 'all'
                                          ? null
                                          : value == 'ungrouped'
                                          ? ''
                                          : value!.substring(6),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: panel,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '${camerasInGroup(_cameras, _group).length}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: muted,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (_focused != null)
                                    TextButton.icon(
                                      onPressed: () => _setFocus(null),
                                      icon: const Icon(
                                        Icons.grid_view,
                                        size: 15,
                                      ),
                                      label: const Text('All cameras'),
                                    )
                                  else ...[
                                    IconButton(
                                      tooltip: 'Single column',
                                      onPressed: () => _layout(1),
                                      icon: Icon(
                                        Icons.view_agenda_outlined,
                                        size: 18,
                                        color: _columns == 1 ? accent : muted,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Camera grid',
                                      onPressed: () => _layout(2),
                                      icon: Icon(
                                        Icons.grid_view_outlined,
                                        size: 18,
                                        color: _columns == 2 ? accent : muted,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Small tiles',
                                      onPressed: () => _layout(3),
                                      icon: Icon(
                                        Icons.apps,
                                        size: 18,
                                        color: _columns == 3 ? accent : muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 18),
                              Expanded(
                                child: _loading
                                    ? const Center(
                                        child: CircularProgressIndicator(),
                                      )
                                    : _loadError != null
                                    ? Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.lock_outline,
                                              size: 32,
                                              color: muted,
                                            ),
                                            const SizedBox(height: 16),
                                            Text(
                                              _loadError!,
                                              textAlign: TextAlign.center,
                                            ),
                                            const SizedBox(height: 16),
                                            FilledButton(
                                              onPressed: _load,
                                              child: const Text('Retry'),
                                            ),
                                          ],
                                        ),
                                      )
                                    : _cameras.isEmpty
                                    ? _EmptyView(
                                        onDiscover: _discover,
                                        onManual: () => _edit(),
                                      )
                                    : _grid(size.maxWidth - (wide ? 300 : 48)),
                              ),
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.lock_outline,
                                    size: 12,
                                    color: muted,
                                  ),
                                  const SizedBox(width: 7),
                                  const Expanded(
                                    child: Text(
                                      'Private by design. Camera details stay on this device.',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: muted,
                                      ),
                                    ),
                                  ),
                                  if (size.maxWidth > 600)
                                    const Text(
                                      'ONVIF + RTSP',
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: muted,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _television(BoxConstraints size) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
    child: Column(
      children: [
        Row(
          children: [
            const Icon(Icons.camera_outlined, color: accent),
            const SizedBox(width: 12),
            const Text(
              'IPCam',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _group == null ? 'all' : 'group:$_group',
                items: [
                  const DropdownMenuItem(
                    value: 'all',
                    child: Text('All cameras'),
                  ),
                  if (_cameras.any((c) => c.group.isEmpty))
                    const DropdownMenuItem(
                      value: 'group:',
                      child: Text('Ungrouped'),
                    ),
                  for (final group in cameraGroups(_cameras))
                    DropdownMenuItem(
                      value: 'group:$group',
                      child: Text(group, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) =>
                    _filter(value == 'all' ? null : value!.substring(6)),
              ),
            ),
            const SizedBox(width: 20),
            IconButton(
              focusNode: _initialFocus,
              tooltip: 'Local captures',
              onPressed: _loading ? null : _showCaptures,
              icon: const Icon(Icons.folder_outlined),
            ),
            IconButton(
              tooltip: _settings.keepAwake
                  ? 'Allow display sleep'
                  : 'Keep display awake',
              onPressed: _awake,
              icon: Icon(
                _settings.keepAwake
                    ? Icons.light_mode
                    : Icons.light_mode_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Full-screen monitoring',
              onPressed: _cameras.isEmpty ? null : () => _monitor(true),
              icon: const Icon(Icons.fullscreen),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _loading || _saving || _loadError != null
                  ? null
                  : _discover,
              icon: const Icon(Icons.add),
              label: const Text('Add camera'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? Center(
                  child: FilledButton(
                    onPressed: _load,
                    child: const Text('Unlock camera library · Retry'),
                  ),
                )
              : _cameras.isEmpty
              ? _EmptyView(onDiscover: _discover, onManual: () => _edit())
              : _grid(size.maxWidth - 64),
        ),
      ],
    ),
  );

  Widget _compact(BoxConstraints size) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.camera_outlined, color: accent, size: 25),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'IPCam',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: 'Local captures',
              focusNode: _initialFocus,
              onPressed: _loading ? null : _showCaptures,
              icon: const Icon(Icons.folder_outlined),
            ),
            PopupMenuButton<String>(
              tooltip: 'Viewing options',
              onSelected: (value) {
                if (value == 'awake') _awake();
                if (value == 'monitor') _monitor(true);
                if (value == 'manual') _edit();
                if (value == 'group' && _group != null && _group!.isNotEmpty) {
                  _editGroup(_group!);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'awake',
                  child: Text(
                    _settings.keepAwake
                        ? 'Allow display sleep'
                        : 'Keep display awake',
                  ),
                ),
                PopupMenuItem(
                  value: 'monitor',
                  enabled: _cameras.isNotEmpty,
                  child: const Text('Full-screen monitoring'),
                ),
                const PopupMenuItem(
                  value: 'manual',
                  child: Text('Add by address'),
                ),
                if (_group != null && _group!.isNotEmpty)
                  const PopupMenuItem(
                    value: 'group',
                    child: Text('Edit group'),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                _focused == null
                    ? 'Live view'
                    : _cameras.firstWhere((c) => c.id == _focused).name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _loading || _saving || _loadError != null
                  ? null
                  : _discover,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add camera'),
            ),
          ],
        ),
        if (size.maxHeight >= 500) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _group == null ? 'all' : 'group:$_group',
                  items: [
                    const DropdownMenuItem(
                      value: 'all',
                      child: Text('All cameras'),
                    ),
                    if (_cameras.any((c) => c.group.isEmpty))
                      const DropdownMenuItem(
                        value: 'group:',
                        child: Text('Ungrouped'),
                      ),
                    for (final group in cameraGroups(_cameras))
                      DropdownMenuItem(
                        value: 'group:$group',
                        child: Text(group, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (value) =>
                      _filter(value == 'all' ? null : value!.substring(6)),
                ),
              ),
              if (_focused != null)
                TextButton(
                  onPressed: () => _setFocus(null),
                  child: const Text('All cameras'),
                ),
              const SizedBox(width: 12),
              const LocalBadge(compact: true),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? SingleChildScrollView(
                  child: Column(
                    children: [
                      Text(_loadError!),
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _cameras.isEmpty
              ? _EmptyView(onDiscover: _discover, onManual: () => _edit())
              : _grid(size.maxWidth - 32),
        ),
      ],
    ),
  );

  Widget _sidebar() => Container(
    width: 224,
    decoration: const BoxDecoration(
      color: Color(0xFF15191B),
      border: Border(right: BorderSide(color: line)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.camera_outlined,
                  size: 23,
                  color: Color(0xFF1A2810),
                ),
              ),
              const SizedBox(width: 11),
              const Text(
                'IPCam',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 48),
          const Padding(
            padding: EdgeInsets.only(left: 10),
            child: Text(
              'WORKSPACE',
              style: TextStyle(fontSize: 9, color: muted, letterSpacing: 1.6),
            ),
          ),
          const SizedBox(height: 14),
          Material(
            color: accent.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(9),
            child: ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
              leading: const Icon(
                Icons.grid_view_outlined,
                size: 18,
                color: accent,
              ),
              title: const Text(
                'Live view',
                style: TextStyle(fontSize: 13, color: accent),
              ),
              trailing: Text(
                '${_cameras.length}',
                style: const TextStyle(fontSize: 11, color: accent),
              ),
              onTap: () => _setFocus(null),
            ),
          ),
          const SizedBox(height: 32),
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'YOUR CAMERAS',
                    style: TextStyle(
                      fontSize: 9,
                      color: muted,
                      letterSpacing: 1.6,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Find cameras',
                  onPressed: _loadError == null && !_loading && !_saving
                      ? _discover
                      : null,
                  icon: const Icon(Icons.add, size: 15, color: muted),
                ),
              ],
            ),
          ),
          if (_cameras.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(10, 10, 10, 0),
              child: Text(
                'A little quiet here.\nAdd your first camera to begin.',
                style: TextStyle(fontSize: 11, color: muted, height: 1.8),
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final group in cameraGroups(_cameras))
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 8),
                    leading: const Icon(
                      Icons.folder_outlined,
                      size: 16,
                      color: muted,
                    ),
                    title: Text(
                      group,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _group == group,
                    onTap: () => _filter(group),
                    trailing: IconButton(
                      tooltip: 'Edit group',
                      icon: const Icon(Icons.more_horiz, size: 16),
                      onPressed: () => _editGroup(group),
                    ),
                  ),
                if (cameraGroups(_cameras).isNotEmpty) const Divider(),
                for (final camera in camerasInGroup(_cameras, _group))
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    leading: const Icon(
                      Icons.videocam_outlined,
                      size: 17,
                      color: muted,
                    ),
                    title: Text(
                      camera.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _focused == camera.id,
                    onTap: () => _setFocus(camera.id),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, size: 19, color: accent),
                SizedBox(height: 11),
                Text(
                  'Just between you\nand your cameras.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'No accounts. No cloud.\nAlways on your terms.',
                  style: TextStyle(fontSize: 10, color: muted, height: 1.7),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Padding(
            padding: EdgeInsets.only(left: 10),
            child: Text(
              'IPCAM  /  0.2',
              style: TextStyle(fontSize: 9, letterSpacing: 1.3, color: muted),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _grid(double width) {
    final cameras = _focused == null
        ? camerasInGroup(_cameras, _group)
        : _cameras.where((c) => c.id == _focused).toList();
    final columns = _focused != null
        ? 1
        : _columns.clamp(1, (width / 340).floor().clamp(1, 3));
    return LayoutBuilder(
      builder: (context, constraints) => GridView.builder(
        itemCount: cameras.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 18,
          mainAxisSpacing: 18,
          mainAxisExtent: cameras.length == 1
              ? math.max(
                  180,
                  math.min(constraints.maxHeight, width * 9 / 16 + 82),
                )
              : ((width - 18 * (columns - 1)) / columns) * 9 / 16 + 82,
        ),
        itemBuilder: (_, index) {
          final camera = cameras[index];
          return DragTarget<String>(
            key: ValueKey(camera.id),
            onWillAcceptWithDetails: (details) =>
                _focused == null && details.data != camera.id,
            onAcceptWithDetails: (details) => _reorder(details.data, camera.id),
            builder: (context, candidates, rejected) => Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: candidates.isEmpty
                    ? null
                    : Border.all(color: accent, width: 2),
              ),
              child: CameraTile(
                key: ValueKey(camera.id),
                session: _sessions[camera.id]!,
                focused: _focused != null,
                onSelectProfile: (token) => _select(camera, token),
                onEdit: () => _edit(camera),
                onRemove: () => _remove(camera),
                onMove: (delta) {
                  final from = _cameras.indexWhere((c) => c.id == camera.id);
                  final to = (from + delta).clamp(0, _cameras.length - 1);
                  _reorder(camera.id, _cameras[to].id);
                },
                onFocus: () =>
                    _setFocus(_focused == camera.id ? null : camera.id),
                dragHandle: _focused != null || Desktop.mobile
                    ? null
                    : Draggable<String>(
                        data: camera.id,
                        feedback: Material(
                          color: panel,
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Text(camera.name),
                          ),
                        ),
                        child: const Tooltip(
                          message: 'Drag to reorder',
                          child: Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.drag_indicator,
                              size: 16,
                              color: muted,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onDiscover, required this.onManual});
  final VoidCallback onDiscover;
  final VoidCallback onManual;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: panel.withValues(alpha: .35),
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(18),
    ),
    child: LayoutBuilder(
      builder: (context, size) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: size.maxHeight),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 8),
                const SizedBox(
                  width: 220,
                  height: 160,
                  child: CustomPaint(painter: _CameraArtwork()),
                ),
                const SizedBox(height: 20),
                const Text(
                  'A clearer view of your space.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -.7,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Connect your first camera and keep an eye on what matters.\nEverything stays right here, on your local network.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12, height: 1.8),
                ),
                const SizedBox(height: 26),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: onDiscover,
                      icon: const Icon(Icons.radar, size: 17),
                      label: const Text('Find cameras'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onManual,
                      icon: const Icon(Icons.link, size: 17),
                      label: const Text('Add by address'),
                    ),
                  ],
                ),
                const SizedBox(height: 38),
                if (size.maxWidth > 650)
                  const Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 32,
                    runSpacing: 16,
                    children: [
                      _Step(number: '01', label: 'Discover nearby'),
                      _Step(number: '02', label: 'Name your camera'),
                      _Step(number: '03', label: 'Choose your resolution'),
                    ],
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.label});
  final String number;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(number, style: const TextStyle(color: accent, fontSize: 10)),
      const SizedBox(width: 9),
      Text(label, style: const TextStyle(fontSize: 10, color: muted)),
    ],
  );
}

class _CameraArtwork extends CustomPainter {
  const _CameraArtwork();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = line;
    canvas.drawCircle(center, 76, stroke);
    canvas.drawCircle(center, 57, stroke..color = line.withValues(alpha: .6));
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 92, height: 67),
      const Radius.circular(17),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFF222A28));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = accent.withValues(alpha: .45),
    );
    canvas.drawCircle(center, 21, Paint()..color = canvasColor);
    canvas.drawCircle(
      center,
      21,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = accent.withValues(alpha: .7),
    );
    canvas.drawCircle(
      center,
      12,
      Paint()..color = accent.withValues(alpha: .12),
    );
    canvas.drawCircle(center, 5, Paint()..color = accent);
    canvas.drawCircle(
      center + const Offset(32, -20),
      2,
      Paint()..color = accent,
    );
    for (final offset in [const Offset(-67, -37), const Offset(64, 43)]) {
      canvas.drawCircle(center + offset, 6, Paint()..color = panel);
      canvas.drawCircle(
        center + offset,
        3,
        Paint()..color = accent.withValues(alpha: .65),
      );
    }
    final plus = center + const Offset(61, -49);
    canvas.drawCircle(plus, 14, Paint()..color = accent);
    final pen = Paint()
      ..color = const Color(0xFF1A2810)
      ..strokeWidth = 1.5;
    canvas.drawLine(plus - const Offset(5, 0), plus + const Offset(5, 0), pen);
    canvas.drawLine(plus - const Offset(0, 5), plus + const Offset(0, 5), pen);
  }

  static const canvasColor = Color(0xFF101315);
  @override
  bool shouldRepaint(_CameraArtwork oldDelegate) => false;
}
