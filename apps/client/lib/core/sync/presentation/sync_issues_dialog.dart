import 'dart:async';

import 'package:billing_baba/core/sync/application/sync_ui_state_provider.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lists local changes the server has not accepted, with a retry action.
Future<void> showSyncIssuesDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const SyncIssuesDialog(),
  );
}

class SyncIssuesDialog extends ConsumerWidget {
  const SyncIssuesDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final issues = ref.watch(syncUiStateProvider.select((s) => s.issues));

    return AlertDialog(
      title: Text(
        issues.isEmpty
            ? 'Everything is synced'
            : issues.length == 1
            ? '1 change has not synced'
            : '${issues.length} changes have not synced',
      ),
      content: SizedBox(
        width: 420,
        child: issues.isEmpty
            ? const Text('There is nothing left to fix.')
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'These are saved on this device. Fix the record and save '
                    'it again, or retry.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: issues.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.warning,
                        ),
                        title: Text(issues[index].title),
                        subtitle: Text(issues[index].message),
                      ),
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (issues.isNotEmpty)
          FilledButton(
            onPressed: () {
              unawaited(ref.read(retryBlockedSyncProvider)());
              Navigator.of(context).pop();
            },
            child: const Text('Retry'),
          ),
      ],
    );
  }
}
