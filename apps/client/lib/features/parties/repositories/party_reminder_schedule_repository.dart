import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';

enum PartyReminderFrequency { once, daily, weekly, monthly, custom }

extension PartyReminderFrequencyX on PartyReminderFrequency {
  String get apiKey => name;

  String get label => switch (this) {
    PartyReminderFrequency.once => 'One Time',
    PartyReminderFrequency.daily => 'Daily',
    PartyReminderFrequency.weekly => 'Weekly',
    PartyReminderFrequency.monthly => 'Monthly',
    PartyReminderFrequency.custom => 'Custom',
  };
}

/// Party payment reminder schedule (local cache + API sync).
class PartyReminderSchedule {
  const PartyReminderSchedule({
    required this.partyId,
    required this.frequency,
    required this.nextReminderAt,
    this.sendCopyToMyself = false,
    this.customIntervalDays,
  });

  factory PartyReminderSchedule.fromJson(Map<String, dynamic> json) {
    return PartyReminderSchedule(
      partyId: json['partyId'] as String,
      frequency: PartyReminderFrequency.values.firstWhere(
        (e) => e.name == json['frequency'],
        orElse: () => PartyReminderFrequency.once,
      ),
      nextReminderAt: DateTime.parse(json['nextReminderAt'] as String),
      sendCopyToMyself: json['sendCopyToMyself'] as bool? ?? false,
      customIntervalDays: json['customIntervalDays'] as int?,
    );
  }

  final String partyId;
  final PartyReminderFrequency frequency;
  final DateTime nextReminderAt;
  final bool sendCopyToMyself;
  final int? customIntervalDays;

  Map<String, dynamic> toJson() => {
    'partyId': partyId,
    'frequency': frequency.name,
    'nextReminderAt': nextReminderAt.toIso8601String(),
    'sendCopyToMyself': sendCopyToMyself,
    if (customIntervalDays != null) 'customIntervalDays': customIntervalDays,
  };
}

typedef PartyReminderScheduleRemoteUpsert =
    Future<void> Function(PartyReminderSchedule schedule);

class PartyReminderScheduleRepository {
  PartyReminderScheduleRepository(
    this._storage,
    this._businessId, {
    this.remoteUpsert,
    this.remoteDelete,
    this.remoteFetchAll,
  });

  final StorageService _storage;
  final String _businessId;
  final PartyReminderScheduleRemoteUpsert? remoteUpsert;
  final Future<void> Function(String partyId)? remoteDelete;
  final Future<Map<String, PartyReminderSchedule>> Function()? remoteFetchAll;

  String get _key => '${StorageKeys.partyReminderSchedule}_$_businessId.json';

  Future<Map<String, PartyReminderSchedule>> loadAll() async {
    if (remoteFetchAll != null) {
      try {
        final remote = await remoteFetchAll!();
        await _persist(remote);
        return remote;
      } on Object {
        // use cache below
      }
    }

    final raw = _storage.read(_key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in json.entries)
          e.key: PartyReminderSchedule.fromJson(
            e.value as Map<String, dynamic>,
          ),
      };
    } on Object {
      return {};
    }
  }

  Future<PartyReminderSchedule?> loadForParty(String partyId) async {
    final all = await loadAll();
    return all[partyId];
  }

  Future<void> save(PartyReminderSchedule schedule) async {
    if (remoteUpsert != null) {
      await remoteUpsert!(schedule);
    }
    final all = await loadAll();
    all[schedule.partyId] = schedule;
    await _persist(all);
  }

  Future<void> clear(String partyId) async {
    if (remoteDelete != null) {
      await remoteDelete!(partyId);
    }
    final all = await loadAll();
    all.remove(partyId);
    await _persist(all);
  }

  Future<void> _persist(Map<String, PartyReminderSchedule> all) async {
    await _storage.write(
      _key,
      jsonEncode({
        for (final e in all.entries) e.key: e.value.toJson(),
      }),
    );
  }
}
