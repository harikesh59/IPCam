class ViewSettings {
  const ViewSettings({
    this.columns = 2,
    this.captureLimitMb = 1024,
    this.keepAwake = false,
  });
  final int columns;
  final int captureLimitMb;
  final bool keepAwake;
  ViewSettings copyWith({int? columns, int? captureLimitMb, bool? keepAwake}) =>
      ViewSettings(
        columns: columns ?? this.columns,
        captureLimitMb: captureLimitMb ?? this.captureLimitMb,
        keepAwake: keepAwake ?? this.keepAwake,
      );
  Map<String, dynamic> toJson() => {
    'columns': columns,
    'captureLimitMb': captureLimitMb,
    'keepAwake': keepAwake,
  };
  factory ViewSettings.fromJson(Map<String, dynamic> json) => ViewSettings(
    columns: ((json['columns'] as int?) ?? 2).clamp(1, 3),
    captureLimitMb: ((json['captureLimitMb'] as int?) ?? 1024).clamp(
      100,
      10240,
    ),
    keepAwake: json['keepAwake'] as bool? ?? false,
  );
}
