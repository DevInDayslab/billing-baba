import 'package:flutter/foundation.dart';

/// Passcode protections switched on for one business **on this device only**.
///
/// Never synced: enabling a passcode here must not affect any other device.
/// Both protections share the same 4-digit PIN.
@immutable
class DevicePasscodeSettings {
  const DevicePasscodeSettings({
    this.appLock = false,
    this.editDelete = false,
  });

  factory DevicePasscodeSettings.fromJson(Map<String, dynamic> json) {
    return DevicePasscodeSettings(
      appLock: json['appLock'] == true,
      editDelete: json['editDelete'] == true,
    );
  }

  static const off = DevicePasscodeSettings();

  /// Ask for the PIN when the app is opened or returned to.
  final bool appLock;

  /// Ask for the PIN before a transaction is edited or deleted.
  final bool editDelete;

  bool get isAnyOn => appLock || editDelete;

  DevicePasscodeSettings copyWith({bool? appLock, bool? editDelete}) {
    return DevicePasscodeSettings(
      appLock: appLock ?? this.appLock,
      editDelete: editDelete ?? this.editDelete,
    );
  }

  Map<String, dynamic> toJson() => {
    'appLock': appLock,
    'editDelete': editDelete,
  };

  @override
  bool operator ==(Object other) =>
      other is DevicePasscodeSettings &&
      other.appLock == appLock &&
      other.editDelete == editDelete;

  @override
  int get hashCode => Object.hash(appLock, editDelete);
}
