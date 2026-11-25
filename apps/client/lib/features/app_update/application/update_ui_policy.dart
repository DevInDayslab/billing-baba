import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';

/// Update prompts are shown signed in or not. They only wait for startup to
/// settle, because leaving the splash screen would discard an open dialog.
bool canShowUpdateUi({
  required String location,
  required AuthStatus authStatus,
}) {
  if (authStatus == AuthStatus.initializing) return false;
  return location.isNotEmpty && location != AppRoutes.splash;
}
