/// Guards pull appliers from overwriting newer local rows with stale server data.
bool shouldApplyPullChange({
  required int incomingSyncVersion,
  required int? existingSyncVersion,
  required bool isDeleted,
}) {
  final existing = existingSyncVersion ?? 0;
  if (incomingSyncVersion > existing) return true;
  if (isDeleted && incomingSyncVersion >= existing) return true;
  return false;
}

/// Value of a nullable column in a pulled row.
///
/// The server sends every column it stores, so a present `null` means another
/// device cleared the field. [local] is kept only when the key is absent.
T? pulledValue<T>(
  Map<String, dynamic>? payload,
  String key,
  T? incoming,
  T? local,
) => payload != null && payload.containsKey(key) ? incoming : local;
