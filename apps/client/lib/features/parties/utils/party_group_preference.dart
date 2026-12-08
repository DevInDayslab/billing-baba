import 'package:shared_preferences/shared_preferences.dart';

/// Pinned default party group / subgroup for new parties, per business.
abstract final class PartyGroupPreference {
  static String _groupKey(String businessId) =>
      'party_pinned_default_group_$businessId';
  static String _subgroupKey(String businessId) =>
      'party_pinned_default_subgroup_$businessId';

  static Future<({String group, String subgroup})> read(
    String businessId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    return (
      group: prefs.getString(_groupKey(businessId)) ?? '',
      subgroup: prefs.getString(_subgroupKey(businessId)) ?? '',
    );
  }

  /// Pins [group]; a pinned subgroup is dropped when it belongs elsewhere.
  static Future<void> writeGroup(
    String businessId,
    String group, {
    required bool keepSubgroup,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_groupKey(businessId), group);
    if (!keepSubgroup) await prefs.remove(_subgroupKey(businessId));
  }

  /// Pins [subgroup] together with its parent [group].
  static Future<void> writeSubgroup(
    String businessId, {
    required String group,
    required String subgroup,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_groupKey(businessId), group);
    await prefs.setString(_subgroupKey(businessId), subgroup);
  }

  static Future<void> clearGroup(String businessId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_groupKey(businessId));
    await prefs.remove(_subgroupKey(businessId));
  }

  static Future<void> clearSubgroup(String businessId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_subgroupKey(businessId));
  }
}
