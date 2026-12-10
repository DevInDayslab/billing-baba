import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True after this device was signed out because its account was deleted
/// (from another device) and its local data has been wiped. The login screen
/// shows a notice while it is true.
final accountDeletedNoticeProvider =
    NotifierProvider<AccountDeletedNoticeNotifier, bool>(
      AccountDeletedNoticeNotifier.new,
    );

class AccountDeletedNoticeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;

  void hide() => state = false;
}
