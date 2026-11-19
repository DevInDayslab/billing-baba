import { randomUUID } from 'node:crypto';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { normalizeIndianMobile } from '../../shared/utils/phone-number';
import { AuthRepository } from '../auth/auth.repository';
import type { NotificationService } from '../notifications/notification.service';
import { getSharedNotificationService } from '../notifications/notification-service.factory';
import type { TodoNotifyPendingBody } from './todo.schema';
import { TodoRepository } from './todo.repository';

export type TodoNotifyDispatchDto = {
  notified: boolean;
  deduped?: boolean;
  error?: {
    code: string;
    message: string;
  };
};

function requireValidPhone(raw: string | null | undefined): string {
  if (!raw?.trim()) {
    throw new AppError(
      'PHONE_REQUIRED',
      'Account phone number is required',
      400,
    );
  }
  const result = normalizeIndianMobile(raw);
  if (!result.ok) {
    throw new AppError('INVALID_PHONE', result.error.message, 400);
  }
  return result.e164;
}

export class TodoNotificationService {
  constructor(
    private readonly todoRepository: TodoRepository,
    private readonly authRepository: AuthRepository,
    private readonly notificationService: NotificationService,
  ) {}

  static fromConfig(_config: AppConfig): TodoNotificationService {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }
    return new TodoNotificationService(
      new TodoRepository(db),
      new AuthRepository(db),
      getSharedNotificationService(_config),
    );
  }

  async notifyPending(
    businessId: string,
    accountId: string,
    body: TodoNotifyPendingBody,
  ): Promise<TodoNotifyDispatchDto> {
    const company = await this.todoRepository.findBusinessSummary(businessId);
    if (!company) {
      throw new AppError('NOT_FOUND', 'Company not found', 404);
    }

    const account = await this.authRepository.findAccountById(accountId);
    if (!account) {
      throw new AppError('NOT_FOUND', 'Account not found', 404);
    }

    const phone = requireValidPhone(body.phone ?? account.phone);

    const tasks = body.tasks.map((task) => ({
      title: task.title,
      reminderAt: task.reminder_at ? new Date(task.reminder_at) : null,
    }));

    const idempotencyKey = `todo:pending:${businessId}:${accountId}:${randomUUID()}`;

    const result = await this.notificationService.sendTodoPendingReminder(
      { phone },
      {
        companyName: company.name,
        tasks,
      },
      {
        idempotencyKey,
        companyId: businessId,
      },
    );

    return {
      notified: result.success,
      deduped: result.deduped === true,
      error: result.error
        ? { code: result.error.code, message: result.error.message }
        : undefined,
    };
  }
}