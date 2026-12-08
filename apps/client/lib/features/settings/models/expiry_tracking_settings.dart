/// Business-wide expiry tracking switch (Settings → Items).
class ExpiryTrackingSettings {
  const ExpiryTrackingSettings({required this.enabled, required this.warnDays});

  static const defaultWarnDays = 30;
  static const minWarnDays = 1;
  static const maxWarnDays = 365;

  static const defaults = ExpiryTrackingSettings(
    enabled: false,
    warnDays: defaultWarnDays,
  );

  final bool enabled;

  /// Amber window: batches expiring within this many days are "expiring soon".
  final int warnDays;

  static int normalizeWarnDays(Object? raw) {
    final value = raw is num ? raw.toInt() : int.tryParse(raw?.toString() ?? '');
    if (value == null || value < minWarnDays) return defaultWarnDays;
    return value > maxWarnDays ? maxWarnDays : value;
  }

  factory ExpiryTrackingSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return defaults;
    return ExpiryTrackingSettings(
      enabled: json['enabled'] == true,
      warnDays: normalizeWarnDays(json['warnDays']),
    );
  }

  Map<String, dynamic> toJson() => {'enabled': enabled, 'warnDays': warnDays};

  ExpiryTrackingSettings copyWith({bool? enabled, int? warnDays}) {
    return ExpiryTrackingSettings(
      enabled: enabled ?? this.enabled,
      warnDays: warnDays == null ? this.warnDays : normalizeWarnDays(warnDays),
    );
  }
}
