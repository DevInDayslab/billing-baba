import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/features/settings/models/settings_tab.dart';

/// Settings sub-pages shown in the desktop sidebar.
class SettingsSubRoute {
  const SettingsSubRoute({
    required this.route,
    required this.label,
    this.showProBadge = false,
  });

  final String route;
  final String label;
  final bool showProBadge;
}

abstract final class SettingsSubRoutes {
  static const items = <SettingsSubRoute>[
    SettingsSubRoute(
      route: AppRoutes.settingsGeneral,
      label: 'GENERAL',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsTransaction,
      label: 'TRANSACTION',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsPrint,
      label: 'PRINT',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsTaxes,
      label: 'TAXES & GST',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsTransactionMessages,
      label: 'TRANSACTION MESSAGE',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsParty,
      label: 'PARTY',
    ),
    SettingsSubRoute(
      route: AppRoutes.itemsSettings,
      label: 'ITEM',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsServiceReminders,
      label: 'SERVICE REMINDERS',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsAccounting,
      label: 'ACCOUNTING',
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsMultiCurrency,
      label: 'MULTI CURRENCY',
      showProBadge: true,
    ),
    SettingsSubRoute(
      route: AppRoutes.settingsIntegrationsNazdikwala,
      label: 'NAZDIKWALA',
    ),
  ];

  /// Deep link for the legacy preferences hub (business profile tab).
  static String generalPreferencesRoute() =>
      AppRoutes.settingsTab(SettingsTab.profile.id);

  /// Human-readable section title for mobile app bars / menu rows.
  static String titleForRoute(String route) {
    for (final item in items) {
      if (item.route == route) return displayLabel(item.label);
    }
    if (route == AppRoutes.settingsBackup) return 'Backup';
    if (route == AppRoutes.settingsPreferences) return 'Settings';
    return 'Settings';
  }

  /// Routes rendered inside the nested settings config shell (section menu → detail).
  static bool isConfigSectionPath(String path) {
    for (final item in items) {
      if (item.route == path) return true;
    }
    return path == AppRoutes.settingsBackup;
  }

  static String displayLabel(String label) {
    return label
        .split(' ')
        .map((word) {
          if (word == '&' || word.isEmpty) return word;
          final lower = word.toLowerCase();
          return lower[0].toUpperCase() + lower.substring(1);
        })
        .join(' ');
  }
}
