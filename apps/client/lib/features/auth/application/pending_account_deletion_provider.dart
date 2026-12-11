import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A sign-in to an account that is scheduled for deletion, waiting for the
/// user to choose: cancel the deletion and continue, or keep it and stay
/// signed out. The session is held only in memory until then; the login
/// screen asks (see PendingAccountDeletionListener).
final pendingAccountDeletionProvider =
    NotifierProvider<PendingAccountDeletionNotifier, AuthSession?>(
      PendingAccountDeletionNotifier.new,
    );

class PendingAccountDeletionNotifier extends Notifier<AuthSession?> {
  @override
  AuthSession? build() => null;

  void hold(AuthSession session) => state = session;

  void clear() => state = null;
}
