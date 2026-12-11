class CameraPreset {
  const CameraPreset(this.token, this.name);
  final String token, name;
}

class CameraControls {
  const CameraControls({
    this.panTilt = false,
    this.zoom = false,
    this.presets = const [],
  });
  final bool panTilt, zoom;
  final List<CameraPreset> presets;
}
