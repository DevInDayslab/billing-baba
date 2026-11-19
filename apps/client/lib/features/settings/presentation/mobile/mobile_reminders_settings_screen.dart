import 'package:billing_baba/features/settings/presentation/desktop/desktop_reminders_settings_screen.dart';
import 'package:flutter/material.dart';

class MobileRemindersSettingsScreen extends StatelessWidget {
  const MobileRemindersSettingsScreen({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return DesktopRemindersSettingsScreen(embedded: embedded);
  }
}