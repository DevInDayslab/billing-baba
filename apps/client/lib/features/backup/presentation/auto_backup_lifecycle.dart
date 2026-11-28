import 'dart:async';

import 'package:billing_baba/features/backup/application/auto_backup_service.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Starts auto-backup polling and mobile resume checks.
class AutoBackupLifecycle extends ConsumerStatefulWidget {
  const AutoBackupLifecycle({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AutoBackupLifecycle> createState() =>
      _AutoBackupLifecycleState();
}

class _AutoBackupLifecycleState extends ConsumerState<AutoBackupLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(autoBackupServiceProvider).initialize());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(autoBackupServiceProvider).onAppResumed());
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(generalSettingsProvider, (previous, next) {
      final wasEnabled = previous?.value?.autoBackupEnabled ?? false;
      final isEnabled = next.value?.autoBackupEnabled ?? false;
      if (wasEnabled != isEnabled) {
        unawaited(ref.read(autoBackupServiceProvider).evaluate());
      }
    });

    return widget.child;
  }
}
