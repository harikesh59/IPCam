class CameraProfile {
  const CameraProfile({
    required this.token,
    required this.name,
    this.width,
    this.height,
    this.codec,
    this.ptzToken,
  });

  final String token;
  final String name;
  final int? width;
  final int? height;
  final String? codec;
  final String? ptzToken;

  String get label => [
    if (width != null && height != null) '$width × $height' else name,
    ?codec,
  ].join(' · ');

  Map<String, dynamic> toJson() => {
    'token': token,
    'name': name,
    'width': width,
    'height': height,
    'codec': codec,
    'ptzToken': ptzToken,
  };

  factory CameraProfile.fromJson(Map<String, dynamic> json) => CameraProfile(
    token: json['token'] as String,
    name: json['name'] as String,
    width: json['width'] as int?,
    height: json['height'] as int?,
    codec: json['codec'] as String?,
    ptzToken: json['ptzToken'] as String?,
  );
}

class Camera {
  const Camera({
    required this.id,
    required this.name,
    required this.endpoint,
    required this.profiles,
    required this.selectedToken,
    this.username = '',
    this.password = '',
    this.deviceId,
    this.lastSeen,
    this.autoQuality = true,
    this.group = '',
  });

  final String id;
  final String name;
  // ONVIF device service, or a direct RTSP URL. Saved only in secure storage.
  final String endpoint;
  final String username;
  final String password;
  final List<CameraProfile> profiles;
  final String selectedToken;
  final String? deviceId;
  final DateTime? lastSeen;
  final bool autoQuality;
  final String group;

  bool get isDirect => Uri.parse(endpoint).scheme == 'rtsp';
  String get host => Uri.parse(endpoint).host;
  CameraProfile get selectedProfile =>
      profiles.firstWhere((p) => p.token == selectedToken);

  Camera copyWith({
    String? endpoint,
    String? selectedToken,
    String? deviceId,
    DateTime? lastSeen,
    bool? autoQuality,
    String? group,
  }) => Camera(
    id: id,
    name: name,
    endpoint: endpoint ?? this.endpoint,
    profiles: profiles,
    selectedToken: selectedToken ?? this.selectedToken,
    username: username,
    password: password,
    deviceId: deviceId ?? this.deviceId,
    lastSeen: lastSeen ?? this.lastSeen,
    autoQuality: autoQuality ?? this.autoQuality,
    group: group ?? this.group,
  );
  Camera select(String token) => copyWith(selectedToken: token);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'endpoint': endpoint,
    'username': username,
    'password': password,
    'profiles': profiles.map((p) => p.toJson()).toList(),
    'selectedToken': selectedToken,
    'deviceId': deviceId,
    'lastSeen': lastSeen?.toUtc().toIso8601String(),
    'autoQuality': autoQuality,
    'group': group,
  };

  factory Camera.fromJson(Map<String, dynamic> json) {
    final profiles = (json['profiles'] as List)
        .map((p) => CameraProfile.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList();
    final selected = json['selectedToken'] as String;
    if (profiles.isEmpty || !profiles.any((p) => p.token == selected)) {
      throw const FormatException('Invalid camera profiles');
    }
    return Camera(
      id: json['id'] as String,
      name: json['name'] as String,
      endpoint: json['endpoint'] as String,
      profiles: profiles,
      selectedToken: selected,
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      deviceId: json['deviceId'] as String?,
      lastSeen: DateTime.tryParse(json['lastSeen'] as String? ?? ''),
      autoQuality: json['autoQuality'] as bool? ?? true,
      group: json['group'] as String? ?? '',
    );
  }
}

CameraProfile viewingProfile(
  Camera camera, {
  required bool focused,
  required bool multiple,
}) {
  if (!camera.autoQuality || camera.isDirect) {
    return camera.selectedProfile;
  }
  final sized =
      camera.profiles
          .where(
            (profile) => (profile.width ?? 0) > 0 && (profile.height ?? 0) > 0,
          )
          .toList()
        ..sort(
          (a, b) => (a.width! * a.height!).compareTo(b.width! * b.height!),
        );
  return (focused || !multiple ? sized.lastOrNull : sized.firstOrNull) ??
      camera.selectedProfile;
}
