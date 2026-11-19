import 'dart:async';

import 'package:billing_baba/features/settings/application/notifications_remote_provider.dart';
import 'package:billing_baba/features/settings/application/whatsapp_settings_provider.dart';
import 'package:billing_baba/features/settings/data/notifications_remote_data_source.dart';
import 'package:billing_baba/features/settings/repositories/notifications_repository.dart';
import 'package:billing_baba/features/tasks/application/tasks_provider.dart';
import 'package:billing_baba/features/tasks/models/task_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sends pending dashboard todos to the signed-in user via Twilio WhatsApp.
abstract final class DashboardTodoWhatsAppActions {
  static var _shareInProgress = false;

  @visibleForTesting
  static List<Map<String, dynamic>> tasksToNotifyPayload(
    List<TaskModel> pendingTasks,
  ) {
    return [
      for (final task in pendingTasks)
        {
          'title': task.title.trim().isEmpty ? 'Untitled reminder' : task.title,
          if (task.reminderAt != null)
            'reminder_at': task.reminderAt!.toUtc().toIso8601String(),
        },
    ];
  }

  static Future<void> sharePendingTasks(
    BuildContext context,
    WidgetRef ref, {
    List<TaskModel>? allTasks,
  }) async {
    if (_shareInProgress) return;
    _shareInProgress = true;
    try {
      final tasks =
          allTasks ?? (ref.read(tasksProvider).value ?? const <TaskModel>[]);
      final pending = TaskSort.filterAndSort(
        tasks,
        filter: TaskFilter.pending,
      );

      if (pending.isEmpty) {
        if (!context.mounted) return;
        _snack(context, 'No pending tasks to send');
        return;
      }

      final enabled = await _ensureWhatsAppEnabled(context, ref);
      if (!enabled || !context.mounted) return;

      final result = await _withLoading(context, () async {
        final repo = await ref.read(notificationsRepositoryProvider.future);
        return repo.sendTodoPendingReminder(
          tasks: tasksToNotifyPayload(pending),
        );
      });
      if (!context.mounted || result == null) return;

      _showDispatchResult(
        context,
        result,
        success: 'Pending tasks sent on WhatsApp',
        deduped: 'Tasks were already sent recently',
      );
    } finally {
      _shareInProgress = false;
    }
  }

  static Future<bool> _ensureWhatsAppEnabled(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final settings = await ref.read(whatsAppSettingsProvider.future);
    if (settings.enabled) return true;
    if (!context.mounted) return false;
    _snack(context, 'Enable WhatsApp Messaging in Settings first');
    return false;
  }

  static Future<T?> _withLoading<T>(
    BuildContext context,
    Future<T> Function() action,
  ) async {
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
    );

    try {
      return await action();
    } on Object catch (e) {
      if (context.mounted) {
        _snack(context, NotificationsRepository.messageFor(e));
      }
      return null;
    } finally {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  static void _showDispatchResult(
    BuildContext context,
    NotifyDispatchResult result, {
    required String success,
    required String deduped,
  }) {
    if (result.notified) {
      _snack(context, result.deduped ? deduped : success);
      return;
    }
    _snack(context, result.errorMessage ?? 'Failed to send on WhatsApp');
  }

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @visibleForTesting
  static void resetShareInProgressForTest() {
    _shareInProgress = false;
  }
}
