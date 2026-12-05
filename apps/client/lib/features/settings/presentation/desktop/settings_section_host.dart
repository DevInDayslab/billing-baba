import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/backup/presentation/desktop/backup_restore_page.dart';
import 'package:billing_baba/features/dashboard/presentation/coming_soon_page.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/coming_soon_page.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/desktop/nazdikwala_integration_screen.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/mobile/mobile_nazdikwala_integration_screen.dart';
import 'package:billing_baba/features/inventory/presentation/item_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/accounting_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/general_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/gst_tax_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/party_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/print_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/reminders_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/transaction_messages_screen.dart';
import 'package:billing_baba/features/settings/presentation/transaction_settings_screen.dart';
import 'package:flutter/material.dart';

/// Keeps settings sections alive on desktop so sidebar tab switches do not remount
/// the whole page (scroll position, in-progress edits, provider-driven UI).
class SettingsSectionHost extends StatefulWidget {
  const SettingsSectionHost({
    required this.path,
    super.key,
  });

  final String path;

  static const hostKey = ValueKey<String>('settings-section-host');

  @override
  State<SettingsSectionHost> createState() => _SettingsSectionHostState();
}

class _SettingsSectionHostState extends State<SettingsSectionHost> {
  static const _sections = <Widget>[
    SizedBox.shrink(),
    GeneralSettingsScreen(),
    TransactionSettingsScreen(),
    PrintSettingsScreen(),
    GstTaxSettingsScreen(),
    TransactionMessagesScreen(),
    PartySettingsScreen(),
    ItemSettingsScreen(),
    const RemindersSettingsScreen(embedded: true),
    AccountingSettingsScreen(),
    ComingSoonPage(title: 'Multi Currency'),
    SettingsScreen(),
    BackupRestorePage(),
    NazdikwalaIntegrationScreen(),
  ];

  static const _paths = <String>[
    AppRoutes.settingsMenu,
    AppRoutes.settingsGeneral,
    AppRoutes.settingsTransaction,
    AppRoutes.settingsPrint,
    AppRoutes.settingsTaxes,
    AppRoutes.settingsTransactionMessages,
    AppRoutes.settingsParty,
    AppRoutes.itemsSettings,
    AppRoutes.settingsServiceReminders,
    AppRoutes.settingsAccounting,
    AppRoutes.settingsMultiCurrency,
    AppRoutes.settingsPreferences,
    AppRoutes.settingsBackup,
    AppRoutes.settingsIntegrationsNazdikwala,
  ];

  static int _indexForPath(String path) {
    final index = _paths.indexOf(path);
    return index >= 0 ? index : 0;
  }

  Widget _mobileSectionForPath(String path) {
    switch (path) {
      // Not implemented on mobile: fall back to General settings instead of
      // showing a placeholder.
      case AppRoutes.settingsServiceReminders:
        return const RemindersSettingsScreen(embedded: true);
      case AppRoutes.settingsMultiCurrency:
        return _sections[_indexForPath(AppRoutes.settingsGeneral)];
      case AppRoutes.settingsBackup:
        return const BackupRestorePage(embedded: true);
      case AppRoutes.settingsIntegrationsNazdikwala:
        return const MobileNazdikwalaIntegrationScreen();
      default:
        return _sections[_indexForPath(path)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = _indexForPath(widget.path);

    if (!AppPlatform.current.isDesktop) {
      return _mobileSectionForPath(widget.path);
    }

    return IndexedStack(
      index: index,
      sizing: StackFit.expand,
      children: _sections,
    );
  }
}
