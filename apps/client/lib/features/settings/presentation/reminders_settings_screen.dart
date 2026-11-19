import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/settings/presentation/desktop/desktop_reminders_settings_screen.dart';
import 'package:billing_baba/features/settings/presentation/mobile/mobile_reminders_settings_screen.dart';
import 'package:flutter/material.dart';

class RemindersSettingsScreen extends StatelessWidget {
  const RemindersSettingsScreen({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    if (AppPlatform.current.isDesktop) {
      return DesktopRemindersSettingsScreen(embedded: embedded);
    }
    return MobileRemindersSettingsScreen(embedded: embedded);
  }
}