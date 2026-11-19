import { TODO_PENDING_REMINDER_TEMPLATE } from './templates';
import { type NotificationContent, renderTemplate } from './types';

export type TodoPendingReminderTaskInput = {
  title: string;
  reminderAt?: Date | null;
};

export type TodoPendingReminderNotificationInput = {
  companyName: string;
  tasks: TodoPendingReminderTaskInput[];
  now?: Date;
};

function startOfDay(value: Date): Date {
  return new Date(value.getFullYear(), value.getMonth(), value.getDate());
}

function formatReminderDate(value: Date): string {
  return value.toLocaleDateString('en-IN', {
    day: '2-digit',
    month: 'short',
  });
}

function formatReminderTime(value: Date): string {
  return value.toLocaleTimeString('en-IN', {
    hour: 'numeric',
    minute: '2-digit',
    hour12: true,
  });
}

function formatTaskLine(
  task: TodoPendingReminderTaskInput,
  now: Date,
): string {
  const title = task.title.trim() || 'Untitled reminder';
  const reminder = task.reminderAt;
  if (!reminder) return `${title} — Pending`;

  const today = startOfDay(now);
  const reminderDay = startOfDay(reminder);
  const tomorrow = new Date(today);
  tomorrow.setDate(tomorrow.getDate() + 1);

  if (reminderDay < today) {
    return `${title} — Overdue (${formatReminderDate(reminder)})`;
  }
  if (reminderDay.getTime() === today.getTime()) {
    return `${title} — Today, ${formatReminderTime(reminder)}`;
  }
  if (reminderDay.getTime() === tomorrow.getTime()) {
    return `${title} — Tomorrow, ${formatReminderDate(reminder)}`;
  }
  return `${title} — Pending (${formatReminderDate(reminder)})`;
}

export function buildTodoPendingReminderNotification(
  input: TodoPendingReminderNotificationInput,
): NotificationContent {
  const now = input.now ?? new Date();
  const companyName = input.companyName.trim() || 'My Business';
  const taskLines = input.tasks
    .map((task, index) => `${index + 1}. ${formatTaskLine(task, now)}`)
    .join('\n');

  const body = renderTemplate(TODO_PENDING_REMINDER_TEMPLATE, {
    company_name: companyName,
    task_count: String(input.tasks.length),
    task_lines: taskLines,
  });

  return {
    type: 'todo_pending_reminder',
    title: 'Pending to-do',
    body,
    metadata: {
      companyName,
      taskCount: input.tasks.length,
    },
    deepLinks: {},
  };
}