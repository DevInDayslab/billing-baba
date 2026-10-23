import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/features/settings/models/party_settings.dart';

/// Redirects when party settings hide hidden ledger routes.
abstract final class PartySettingsRouteGuard {
  static String? redirect(String location, PartySettings settings) {
    if (settings.hiddenLedgerEnabled) return null;
    if (location == AppRoutes.partyHiddenLedger ||
        location.startsWith('${AppRoutes.partyHiddenLedger}/')) {
      return AppRoutes.partyDetails;
    }
    return null;
  }
}
