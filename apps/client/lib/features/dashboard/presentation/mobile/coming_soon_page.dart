import 'package:billing_baba/shared/widgets/mobile/mobile_empty_state.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_settings_detail_page.dart';
import 'package:flutter/material.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

class MobileComingSoonPage extends StatelessWidget {
  const MobileComingSoonPage({
    required this.title,
    this.embedded = false,
    super.key,
  });

  final String title;

  /// When true, parent shell (e.g. mobile settings layout) supplies the app bar.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return MobileSettingsDetailPage(
      title: title,
      embedded: embedded,
      body: MobileEmptyState(
        title: '$title coming soon',
        message: 'This feature is under development.',
        icon: LucideIcons.construction,
      ),
    );
  }
}
