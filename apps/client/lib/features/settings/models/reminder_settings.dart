/// Automated WhatsApp reminder configuration (synced per business).
enum ReminderCadence { daily, weekly, monthly, custom }

extension ReminderCadenceX on ReminderCadence {
  String get storageKey => name;

  String get label => switch (this) {
    ReminderCadence.daily => 'Daily',
    ReminderCadence.weekly => 'Weekly',
    ReminderCadence.monthly => 'Monthly',
    ReminderCadence.custom => 'Custom',
  };

  static ReminderCadence fromStorageKey(String? key) {
    return ReminderCadence.values.firstWhere(
      (e) => e.name == key,
      orElse: () => ReminderCadence.weekly,
    );
  }
}

/// One automated reminder channel (party payment, scheduled party, todos, …).
class AutomatedReminderConfig {
  const AutomatedReminderConfig({
    required this.enabled,
    required this.cadence,
    required this.customIntervalDays,
    required this.additionalMessage,
    required this.sendCopyToMyself,
  });

  factory AutomatedReminderConfig.defaults({bool enabled = true}) {
    return AutomatedReminderConfig(
      enabled: enabled,
      cadence: ReminderCadence.weekly,
      customIntervalDays: 7,
      additionalMessage: '',
      sendCopyToMyself: false,
    );
  }

  final bool enabled;
  final ReminderCadence cadence;
  final int customIntervalDays;
  final String additionalMessage;
  final bool sendCopyToMyself;

  AutomatedReminderConfig copyWith({
    bool? enabled,
    ReminderCadence? cadence,
    int? customIntervalDays,
    String? additionalMessage,
    bool? sendCopyToMyself,
  }) {
    return AutomatedReminderConfig(
      enabled: enabled ?? this.enabled,
      cadence: cadence ?? this.cadence,
      customIntervalDays: customIntervalDays ?? this.customIntervalDays,
      additionalMessage: additionalMessage ?? this.additionalMessage,
      sendCopyToMyself: sendCopyToMyself ?? this.sendCopyToMyself,
    );
  }

  factory AutomatedReminderConfig.fromJson(Map<String, dynamic> json) {
    return AutomatedReminderConfig(
      enabled: json['enabled'] as bool? ?? true,
      cadence: ReminderCadenceX.fromStorageKey(json['cadence'] as String?),
      customIntervalDays: _clampDays(json['customIntervalDays']),
      additionalMessage: json['additionalMessage'] as String? ?? '',
      sendCopyToMyself: json['sendCopyToMyself'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'cadence': cadence.storageKey,
    'customIntervalDays': customIntervalDays,
    'additionalMessage': additionalMessage,
    'sendCopyToMyself': sendCopyToMyself,
  };
}

class ReminderSettings {
  const ReminderSettings({
    required this.masterAutomatedRemindersEnabled,
    required this.partyPayment,
    required this.partyScheduled,
    required this.todoPending,
    required this.serviceReminders,
    required this.partyPaymentDueDays,
    required this.partyShareIncludeCreditLimit,
    required this.partyShareIncludePhone,
    required this.partyShareIncludeBalance,
  });

  factory ReminderSettings.defaults() {
    return ReminderSettings(
      masterAutomatedRemindersEnabled: true,
      partyPayment: AutomatedReminderConfig.defaults(),
      partyScheduled: AutomatedReminderConfig.defaults(),
      todoPending: AutomatedReminderConfig.defaults(enabled: false),
      serviceReminders: AutomatedReminderConfig.defaults(enabled: false),
      partyPaymentDueDays: 15,
      partyShareIncludeCreditLimit: true,
      partyShareIncludePhone: true,
      partyShareIncludeBalance: true,
    );
  }

  /// Builds settings from legacy party settings when reminder blob is absent.
  factory ReminderSettings.fromLegacyPartySettings({
    required bool paymentReminderEnabled,
    required int paymentReminderDueDays,
    required String reminderAdditionalMessage,
  }) {
    return ReminderSettings.defaults().copyWith(
      partyPayment: AutomatedReminderConfig.defaults(
        enabled: paymentReminderEnabled,
      ).copyWith(additionalMessage: reminderAdditionalMessage),
      partyPaymentDueDays: paymentReminderDueDays,
    );
  }

  final bool masterAutomatedRemindersEnabled;
  final AutomatedReminderConfig partyPayment;
  final AutomatedReminderConfig partyScheduled;
  final AutomatedReminderConfig todoPending;
  final AutomatedReminderConfig serviceReminders;
  final int partyPaymentDueDays;
  final bool partyShareIncludeCreditLimit;
  final bool partyShareIncludePhone;
  final bool partyShareIncludeBalance;

  bool get partyPaymentRemindersEnabled =>
      masterAutomatedRemindersEnabled && partyPayment.enabled;

  bool get partyScheduledRemindersEnabled =>
      masterAutomatedRemindersEnabled && partyScheduled.enabled;

  bool get todoPendingRemindersEnabled =>
      masterAutomatedRemindersEnabled && todoPending.enabled;

  ReminderSettings copyWith({
    bool? masterAutomatedRemindersEnabled,
    AutomatedReminderConfig? partyPayment,
    AutomatedReminderConfig? partyScheduled,
    AutomatedReminderConfig? todoPending,
    AutomatedReminderConfig? serviceReminders,
    int? partyPaymentDueDays,
    bool? partyShareIncludeCreditLimit,
    bool? partyShareIncludePhone,
    bool? partyShareIncludeBalance,
  }) {
    return ReminderSettings(
      masterAutomatedRemindersEnabled:
          masterAutomatedRemindersEnabled ??
          this.masterAutomatedRemindersEnabled,
      partyPayment: partyPayment ?? this.partyPayment,
      partyScheduled: partyScheduled ?? this.partyScheduled,
      todoPending: todoPending ?? this.todoPending,
      serviceReminders: serviceReminders ?? this.serviceReminders,
      partyPaymentDueDays: partyPaymentDueDays ?? this.partyPaymentDueDays,
      partyShareIncludeCreditLimit:
          partyShareIncludeCreditLimit ?? this.partyShareIncludeCreditLimit,
      partyShareIncludePhone:
          partyShareIncludePhone ?? this.partyShareIncludePhone,
      partyShareIncludeBalance:
          partyShareIncludeBalance ?? this.partyShareIncludeBalance,
    );
  }

  factory ReminderSettings.fromJson(Map<String, dynamic> json) {
    final defaults = ReminderSettings.defaults();
    return ReminderSettings(
      masterAutomatedRemindersEnabled:
          json['masterAutomatedRemindersEnabled'] as bool? ??
          defaults.masterAutomatedRemindersEnabled,
      partyPayment: json['partyPayment'] is Map<String, dynamic>
          ? AutomatedReminderConfig.fromJson(
              json['partyPayment'] as Map<String, dynamic>,
            )
          : defaults.partyPayment,
      partyScheduled: json['partyScheduled'] is Map<String, dynamic>
          ? AutomatedReminderConfig.fromJson(
              json['partyScheduled'] as Map<String, dynamic>,
            )
          : defaults.partyScheduled,
      todoPending: json['todoPending'] is Map<String, dynamic>
          ? AutomatedReminderConfig.fromJson(
              json['todoPending'] as Map<String, dynamic>,
            )
          : defaults.todoPending,
      serviceReminders: json['serviceReminders'] is Map<String, dynamic>
          ? AutomatedReminderConfig.fromJson(
              json['serviceReminders'] as Map<String, dynamic>,
            )
          : defaults.serviceReminders,
      partyPaymentDueDays: _clampDays(
        json['partyPaymentDueDays'] ?? defaults.partyPaymentDueDays,
      ),
      partyShareIncludeCreditLimit:
          json['partyShareIncludeCreditLimit'] as bool? ??
          defaults.partyShareIncludeCreditLimit,
      partyShareIncludePhone:
          json['partyShareIncludePhone'] as bool? ??
          defaults.partyShareIncludePhone,
      partyShareIncludeBalance:
          json['partyShareIncludeBalance'] as bool? ??
          defaults.partyShareIncludeBalance,
    );
  }

  Map<String, dynamic> toJson() => {
    'masterAutomatedRemindersEnabled': masterAutomatedRemindersEnabled,
    'partyPayment': partyPayment.toJson(),
    'partyScheduled': partyScheduled.toJson(),
    'todoPending': todoPending.toJson(),
    'serviceReminders': serviceReminders.toJson(),
    'partyPaymentDueDays': partyPaymentDueDays,
    'partyShareIncludeCreditLimit': partyShareIncludeCreditLimit,
    'partyShareIncludePhone': partyShareIncludePhone,
    'partyShareIncludeBalance': partyShareIncludeBalance,
  };
}

int _clampDays(Object? raw) {
  final parsed = raw is num ? raw.toInt() : int.tryParse('$raw');
  if (parsed == null) return 7;
  return parsed.clamp(1, 365);
}