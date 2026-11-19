import { describe, expect, test } from 'bun:test';
import { buildTodoPendingReminderNotification } from '../../../src/notifications/todo-pending-reminder-notification';

describe('buildTodoPendingReminderNotification', () => {
  test('renders numbered pending tasks', () => {
    const now = new Date('2026-11-19T14:00:00+05:30');
    const content = buildTodoPendingReminderNotification({
      companyName: 'Test',
      now,
      tasks: [
        { title: 'Follow payment', reminderAt: new Date('2026-11-18T10:00:00') },
        { title: 'Call supplier', reminderAt: null },
      ],
    });

    expect(content.type).toBe('todo_pending_reminder');
    expect(content.body).toContain('Pending to-do (Test)');
    expect(content.body).toContain('2 tasks');
    expect(content.body).toContain('1. Follow payment — Overdue');
    expect(content.body).toContain('2. Call supplier — Pending');
  });
});