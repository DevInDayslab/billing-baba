import 'package:billing_baba/features/dashboard/application/dashboard_todo_whatsapp_actions.dart';
import 'package:billing_baba/features/tasks/models/task_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DashboardTodoWhatsAppActions', () {
    test('tasksToNotifyPayload maps pending task fields', () {
      final now = DateTime.utc(2026, 11, 19, 8, 30);
      final tasks = [
        TaskModel(
          id: '1',
          title: 'Follow payment',
          createdAt: now,
          updatedAt: now,
          reminderAt: DateTime(2026, 11, 18, 10),
        ),
        TaskModel(
          id: '2',
          title: '   ',
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final payload = DashboardTodoWhatsAppActions.tasksToNotifyPayload(tasks);

      expect(payload.length, 2);
      expect(payload[0]['title'], 'Follow payment');
      expect(payload[0]['reminder_at'], isA<String>());
      expect(payload[1]['title'], 'Untitled reminder');
      expect(payload[1].containsKey('reminder_at'), isFalse);
    });
  });
}