import { describe, expect, mock, test } from 'bun:test';
import { NotificationService } from '../../../src/modules/notifications/notification.service';
import {
  isWhatsappFreeformBlockedError,
  sanitizeNotificationTemplateVariable,
} from '../../../src/modules/notifications/notification-template-variable';
import type {
  NotificationProvider,
  NotificationSendResult,
  SendTemplateParams,
  SendTextParams,
} from '../../../src/providers/notification';

const todoInput = {
  companyName: 'Test Co',
  now: new Date('2026-11-19T14:00:00+05:30'),
  tasks: [{ title: 'Follow payment', reminderAt: new Date('2026-11-18T10:00:00') }],
};

const baseConfig = {
  invitationExpiryHours: 24,
  notificationIdempotencyTtlHours: 24,
  environment: 'test' as const,
};

describe('sanitizeNotificationTemplateVariable', () => {
  test('strips newlines and collapses spaces', () => {
    const raw = 'Line one\n\tLine two   with   gaps';
    expect(sanitizeNotificationTemplateVariable(raw)).toBe(
      'Line one Line two with gaps',
    );
  });

  test('truncates to max length with ellipsis', () => {
    const long = 'x'.repeat(950);
    const out = sanitizeNotificationTemplateVariable(long, 900);
    expect(out.length).toBe(900);
    expect(out.endsWith('...')).toBe(true);
  });
});

describe('isWhatsappFreeformBlockedError', () => {
  test('SESSION_WINDOW qualifies', () => {
    expect(
      isWhatsappFreeformBlockedError({
        code: 'SESSION_WINDOW',
        message: '',
        retryable: false,
      }),
    ).toBe(true);
  });

  test('provider codes 21654 and 63016 qualify', () => {
    expect(
      isWhatsappFreeformBlockedError({
        code: 'PROVIDER_ERROR',
        message: '',
        retryable: false,
        providerCode: '21654',
      }),
    ).toBe(true);
    expect(
      isWhatsappFreeformBlockedError({
        code: 'PROVIDER_ERROR',
        message: '',
        retryable: false,
        providerCode: '63016',
      }),
    ).toBe(true);
  });
});

describe('NotificationService.sendTodoPendingReminder', () => {
  test('freeform success does not call sendTemplate', async () => {
    const sendTemplate = mock(
      async (): Promise<NotificationSendResult> => ({
        success: true,
        providerMessageId: 'HX_TEMPLATE',
      }),
    );
    const sendText = mock(
      async (): Promise<NotificationSendResult> => ({
        success: true,
        providerMessageId: 'SM_FREEFORM',
      }),
    );
    const provider: NotificationProvider = {
      name: 'mock',
      sendText,
      sendTemplate,
    };
    const service = new NotificationService(
      provider,
      { ...baseConfig, twilioContentSidTodoReminder: 'HX123' },
      null,
    );

    const result = await service.sendTodoPendingReminder(
      { phone: '+918920108002' },
      todoInput,
      { idempotencyKey: 'todo:1' },
    );

    expect(result.success).toBe(true);
    expect(sendText).toHaveBeenCalledTimes(1);
    expect(sendTemplate).toHaveBeenCalledTimes(0);
  });

  test('freeform blocked with provider 21654 uses template when SID is set', async () => {
    const sendTemplate = mock(
      async (params: SendTemplateParams): Promise<NotificationSendResult> => {
        expect(params.templateId).toBe('HX_TODO');
        expect(params.variables?.['1']).toContain('Follow payment');
        expect(params.variables?.['1']).not.toMatch(/[\n\t]/);
        return { success: true, providerMessageId: 'HX_OK' };
      },
    );
    const sendText = mock(
      async (): Promise<NotificationSendResult> => ({
        success: false,
        error: {
          code: 'SESSION_WINDOW',
          message: 'outside window',
          retryable: false,
          providerCode: '21654',
        },
      }),
    );
    const provider: NotificationProvider = {
      name: 'mock',
      sendText,
      sendTemplate,
    };
    const service = new NotificationService(
      provider,
      { ...baseConfig, twilioContentSidTodoReminder: 'HX_TODO' },
      null,
    );

    const result = await service.sendTodoPendingReminder(
      { phone: '+918920108002' },
      todoInput,
      { idempotencyKey: 'todo:2' },
    );

    expect(result.success).toBe(true);
    expect(result.providerMessageId).toBe('HX_OK');
    expect(sendText).toHaveBeenCalledTimes(1);
    expect(sendTemplate).toHaveBeenCalledTimes(1);
  });

  test('returns original freeform failure when todo content SID is unset', async () => {
    const sendTemplate = mock(
      async (): Promise<NotificationSendResult> => ({
        success: true,
        providerMessageId: 'HX_UNUSED',
      }),
    );
    const sendText = mock(
      async (_params: SendTextParams): Promise<NotificationSendResult> => ({
        success: false,
        error: {
          code: 'SESSION_WINDOW',
          message: 'provider detail',
          retryable: false,
          providerCode: '63016',
        },
      }),
    );
    const provider: NotificationProvider = {
      name: 'mock',
      sendText,
      sendTemplate,
    };
    const service = new NotificationService(
      provider,
      { ...baseConfig },
      null,
    );

    const result = await service.sendTodoPendingReminder(
      { phone: '+918920108002' },
      todoInput,
      { idempotencyKey: 'todo:3' },
    );

    expect(result.success).toBe(false);
    expect(result.error?.code).toBe('SESSION_WINDOW');
    expect(result.error?.providerCode).toBe('63016');
    expect(sendTemplate).toHaveBeenCalledTimes(0);
  });
});