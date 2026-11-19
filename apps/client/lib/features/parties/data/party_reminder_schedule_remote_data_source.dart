import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/features/parties/repositories/party_reminder_schedule_repository.dart';
import 'package:dio/dio.dart';

class PartyReminderScheduleRemoteDataSource {
  PartyReminderScheduleRemoteDataSource(this._dio);

  final Dio _dio;

  Future<Map<String, PartyReminderSchedule>> fetchAll() async {
    final response = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.partyReminderSchedules,
    );
    final list =
        (response.data?['data'] as List<dynamic>?) ?? const <dynamic>[];
    final map = <String, PartyReminderSchedule>{};
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final schedule = _fromApiJson(raw);
      map[schedule.partyId] = schedule;
    }
    return map;
  }

  Future<void> upsert(PartyReminderSchedule schedule) async {
    await _dio.put<void>(
      ApiEndpoints.partyReminderSchedule(schedule.partyId),
      data: _toApiJson(schedule),
    );
  }

  Future<void> delete(String partyId) async {
    await _dio.delete<void>(ApiEndpoints.partyReminderSchedule(partyId));
  }

  static PartyReminderSchedule _fromApiJson(Map<String, dynamic> json) {
    return PartyReminderSchedule(
      partyId: json['party_id'] as String,
      frequency: _frequencyFromApi(json['frequency'] as String?),
      nextReminderAt: DateTime.parse(json['next_reminder_at'] as String).toLocal(),
      sendCopyToMyself: json['send_copy_to_myself'] as bool? ?? false,
      customIntervalDays: json['custom_interval_days'] as int?,
    );
  }

  static Map<String, dynamic> _toApiJson(PartyReminderSchedule schedule) {
    return {
      'frequency': schedule.frequency.apiKey,
      'next_reminder_at': schedule.nextReminderAt.toUtc().toIso8601String(),
      if (schedule.frequency == PartyReminderFrequency.custom)
        'custom_interval_days': schedule.customIntervalDays ?? 7,
      'send_copy_to_myself': schedule.sendCopyToMyself,
    };
  }

  static PartyReminderFrequency _frequencyFromApi(String? raw) {
    return PartyReminderFrequency.values.firstWhere(
      (e) => e.apiKey == raw,
      orElse: () => PartyReminderFrequency.once,
    );
  }
}