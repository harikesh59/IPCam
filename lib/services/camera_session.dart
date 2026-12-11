import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/camera.dart';
import 'onvif_client.dart';
import 'reconnect.dart';
import 'camera_player.dart';
import 'capture_store.dart';
import 'local_recorder.dart';
import 'connection_problem.dart';
import 'desktop.dart';

import 'dart:io';

/// A connection belongs to a camera, so navigating the UI never destroys it.
class CameraSession extends ChangeNotifier {
  CameraSession(
    this.camera, {
    required this.onSeen,
    required this.onRediscover,
    required this.captures,
    required this.onNotice,
  }) {
    player = CameraPlayer(
      configuration: const PlayerConfiguration(
        title: 'IPCam',
        bufferSize: 2 * 1024 * 1024,
        protocolWhitelist: ['tcp', 'rtp', 'udp'],
      ),
    );
    video = VideoController(player);
    lastSeen = camera.lastSeen;
    _subscriptions.add(player.stream.error.listen(_playbackError));
    _subscriptions.add(
      player.stream.log.listen((log) {
        _playbackHint = playbackProblem(log.text) ?? _playbackHint;
      }),
    );
    _subscriptions.add(
      player.stream.width.listen((width) {
        if (width != null && width > 0 && error == null) _live();
      }),
    );
    _subscriptions.add(
      player.stream.buffering.listen((value) {
        if (_disposed || _suspended || !_acceptFrames || error != null) return;
        buffering = value;
        if (value) {
          _watchBuffer();
        } else if (isLive) {
          _timeout?.cancel();
        }
        notifyListeners();
      }),
    );
    _subscriptions.add(
      player.stream.completed.listen((ended) {
        if (ended && _acceptFrames) {
          unawaited(_fail('The camera stopped streaming'));
        }
      }),
    );
    unawaited(retryNow());
  }

  Camera camera;
  final CaptureStore captures;
  final void Function(String) onNotice;
  String? recordingPath;
  DateTime? recordingSince;
  Timer? _recordingMonitor;
  bool _startingRecording = false;
  LocalRecorder? _recorder;
  Future<void>? _stopRecordingTask;
  bool _viewFocused = false;
  bool _viewMultiple = false;
  bool get recording => recordingPath != null;
  bool get recordingBusy => _startingRecording || _stopRecordingTask != null;

  Future<void> snapshot() async {
    if (!isLive || buffering) {
      throw const CaptureException(
        'Wait until the camera is live before taking a snapshot.',
      );
    }
    if (Desktop.mobile) {
      final file = await captures.allocate(
        camera.name,
        'png',
        reserveBytes: 1024 * 1024,
      );
      try {
        final uri = await OnvifClient().stream(
          camera.select(activeProfile.token),
        );
        await LocalRecorder.snapshot(uri, file.path);
        if (await captures.usage() > captures.limitBytes) {
          throw const CaptureException(
            'The capture storage limit was reached.',
          );
        }
      } catch (_) {
        if (await file.exists()) await file.delete();
        rethrow;
      }
      return;
    }
    final bytes = await player.screenshot(format: 'image/png');
    if (bytes == null) {
      throw const CaptureException('This camera could not provide a snapshot.');
    }
    await captures.snapshot(camera.name, bytes);
  }

  Future<void> startRecording() async {
    if (recording || recordingBusy || _disposed) return;
    if (!isLive || buffering) {
      throw const CaptureException(
        'Wait until the camera is live before recording.',
      );
    }
    _startingRecording = true;
    notifyListeners();
    File? file;
    try {
      file = await captures.allocate(
        camera.name,
        'mkv',
        reserveBytes: 10 * 1024 * 1024,
      );
      if (_disposed) {
        await file.delete();
        return;
      }
      recordingPath = file.path;
      final uri = await OnvifClient().stream(
        camera.select(activeProfile.token),
      );
      if (_disposed) {
        await file.delete();
        recordingPath = null;
        return;
      }
      final recorder = await LocalRecorder.start(uri, file.path);
      if (_disposed || _suspended || recordingPath != file.path) {
        await recorder.stop();
        return;
      }
      _recorder = recorder;
      recordingSince = DateTime.now();
      recorder.onExit = () {
        if (_recorder != recorder || _disposed) return;
        _recordingMonitor?.cancel();
        _recorder = null;
        recordingPath = null;
        recordingSince = null;
        onNotice(
          'Recording stopped because the camera stream ended. Any captured data stays in Local captures.',
        );
        setView(focused: _viewFocused, multiple: _viewMultiple);
        notifyListeners();
        unawaited(recorder.stop());
      };
      if (_disposed || recordingPath != file.path) {
        await stopRecording(restoreQuality: false);
        return;
      }
      final recordingFile = file;
      _recordingMonitor = Timer.periodic(const Duration(seconds: 1), (_) async {
        if (recordingPath != recordingFile.path || _stopRecordingTask != null) {
          return;
        }
        try {
          final usage = await captures.usage();
          final started = recordingSince;
          if (recordingPath != recordingFile.path || started == null) return;
          if (usage >= captures.limitBytes) {
            await stopRecording();
            onNotice(
              'Recording stopped because the capture storage limit was reached.',
            );
          } else if (DateTime.now().difference(started) >
                  const Duration(seconds: 12) &&
              (!await recordingFile.exists() ||
                  await recordingFile.length() == 0)) {
            await stopRecording();
            onNotice('The camera did not produce a recording.');
          }
        } on FileSystemException {
          await stopRecording();
          onNotice('Recording stopped: local storage is unavailable.');
        }
      });
    } catch (error) {
      try {
        await _recorder?.stop();
      } catch (_) {
        /* An exited recorder is already stopped. */
      }
      _recorder = null;
      recordingPath = null;
      recordingSince = null;
      if (file != null && await file.exists() && await file.length() == 0) {
        await file.delete();
      }
      if (error is CaptureException) rethrow;
      throw const CaptureException('Could not start recording this stream.');
    } finally {
      _startingRecording = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> stopRecording({bool restoreQuality = true}) {
    if (_stopRecordingTask != null) return _stopRecordingTask!;
    if (!recording) return Future<void>.value();
    _recordingMonitor?.cancel();
    final result = (() async {
      try {
        final recorder = _recorder;
        _recorder = null;
        await recorder?.stop();
      } finally {
        recordingPath = null;
        recordingSince = null;
      }
    })();
    return _stopRecordingTask = result.whenComplete(() {
      _stopRecordingTask = null;
      if (!_disposed) {
        if (restoreQuality) {
          setView(focused: _viewFocused, multiple: _viewMultiple);
        }
        notifyListeners();
      }
    });
  }

  late final Player player;
  late final VideoController video;
  final void Function(DateTime) onSeen;
  final VoidCallback onRediscover;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _timeout;
  Timer? _retry;
  bool _disposed = false;
  bool _suspended = false;
  bool _acceptFrames = false;
  int _generation = 0;
  int failures = 0;
  bool isLive = false;
  bool buffering = true;
  bool muted = true;
  String? error;
  ConnectionProblem? problem;
  ConnectionProblem? _playbackHint;
  DateTime? lastSeen;
  DateTime? retryAt;
  CameraProfile? _viewProfile;
  CameraProfile get activeProfile => _viewProfile ?? camera.selectedProfile;

  void setView({required bool focused, required bool multiple}) {
    _viewFocused = focused;
    _viewMultiple = multiple;
    if (recording || recordingBusy || _disposed) return;
    final profile = viewingProfile(
      camera,
      focused: focused,
      multiple: multiple,
    );
    if (profile.token == activeProfile.token) return;
    _viewProfile = profile;
    unawaited(retryNow());
  }

  void update(Camera value) {
    final reconnect =
        value.endpoint != camera.endpoint ||
        value.selectedToken != camera.selectedToken ||
        value.username != camera.username ||
        value.password != camera.password;
    camera = value;
    if (reconnect) {
      _viewProfile = null;
      unawaited(retryNow());
    } else {
      notifyListeners();
    }
  }

  void _live() {
    if (_disposed || _suspended || !_acceptFrames) return;
    final firstFrame = !isLive;
    isLive = true;
    buffering = false;
    failures = 0;
    error = null;
    _timeout?.cancel();
    _retry?.cancel();
    retryAt = null;
    problem = null;
    _playbackHint = null;
    if (firstFrame) {
      lastSeen = DateTime.now();
      onSeen(lastSeen!);
    }
    notifyListeners();
  }

  void _playbackError(String message) {
    if (!_acceptFrames) return;
    final issue =
        playbackProblem(message) ?? _playbackHint ?? ConnectionProblem.stream;
    unawaited(_fail(problemMessage(issue), issue: issue));
  }

  void _watchBuffer() {
    _timeout?.cancel();
    _timeout = Timer(
      const Duration(seconds: 25),
      () => _fail(
        problemMessage(ConnectionProblem.timeout),
        issue: ConnectionProblem.timeout,
      ),
    );
  }

  Future<void> _fail(
    String message, {
    ConnectionProblem issue = ConnectionProblem.stream,
  }) async {
    if (_disposed || _suspended || error != null) return;
    final generation = ++_generation;
    _acceptFrames = false;
    _timeout?.cancel();
    if (isLive) {
      lastSeen = DateTime.now();
      onSeen(lastSeen!);
    }
    error = message;
    problem = issue;
    isLive = false;
    buffering = false;
    failures++;
    final delay = reconnectDelay(failures);
    retryAt = issue == ConnectionProblem.credentials
        ? null
        : DateTime.now().add(delay);
    notifyListeners();
    try {
      if (recording) {
        await stopRecording(restoreQuality: false);
        onNotice('Recording saved before the camera disconnected.');
      }
      await player.stop();
    } catch (_) {
      /* A disconnected player may already be stopped. */
    }
    if (_disposed || _suspended || generation != _generation) return;
    _retry?.cancel();
    if (issue != ConnectionProblem.credentials) _retry = Timer(delay, retryNow);
    if (failures >= 2 &&
        [
          ConnectionProblem.network,
          ConnectionProblem.timeout,
        ].contains(issue)) {
      onRediscover();
    }
  }

  Future<void> retryNow() async {
    if (_disposed || _suspended) return;
    _retry?.cancel();
    _timeout?.cancel();
    final generation = ++_generation;
    _acceptFrames = false;
    error = null;
    problem = null;
    _playbackHint = null;
    retryAt = null;
    isLive = false;
    buffering = true;
    notifyListeners();
    try {
      if (recording) await stopRecording(restoreQuality: false);
      // open() already stops and replaces the prior media.
      if (_disposed || _suspended || generation != _generation) return;
      final uri = await OnvifClient().stream(
        camera.select(activeProfile.token),
      );
      if (_disposed || _suspended || generation != _generation) return;
      final native = player.platform;
      if (native is NativePlayer) {
        await native.setProperty('rtsp-transport', 'tcp');
        await native.setProperty('network-timeout', '10');
      }
      if (_disposed || _suspended || generation != _generation) return;
      await player.setVolume(muted ? 0 : 100);
      if (_disposed || _suspended || generation != _generation) return;
      _acceptFrames = true;
      _watchBuffer();
      await player.open(Media(uri.toString()));
    } catch (failure) {
      if (generation == _generation) {
        final issue = failure is CameraConnectionException
            ? failure.problem
            : failure is FormatException
            ? ConnectionProblem.endpoint
            : ConnectionProblem.network;
        await _fail(problemMessage(issue), issue: issue);
      }
    }
  }

  Future<void> setMuted(bool value) async {
    await player.setVolume(value ? 0 : 100);
    if (_disposed || _suspended) return;
    muted = value;
    notifyListeners();
  }

  Future<void> setActive(bool active) async {
    if (_disposed || _suspended == !active) return;
    _suspended = !active;
    if (active) {
      await retryNow();
    } else {
      _generation++;
      _acceptFrames = false;
      _retry?.cancel();
      _timeout?.cancel();
      await stopRecording(restoreQuality: false);
      await player.stop();
      isLive = false;
      buffering = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> close() async {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _timeout?.cancel();
    _retry?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    try {
      await stopRecording(restoreQuality: false);
    } finally {
      await player.dispose();
    }
    super.dispose();
  }
}
