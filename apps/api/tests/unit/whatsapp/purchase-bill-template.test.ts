import { describe, expect, test } from 'bun:test';
import {
  formatBillDate,
  purchaseBillTemplateVariables,
  templateValue,
} from '../../../src/modules/ai-assistant/actions/sharing';
import { awaitMessageOutcome } from '../../../src/modules/whatsapp/twilio-api';

const creds = { accountSid: 'AC1', authToken: 't' };
const noSleep = async () => {};
const statuses = (...list: object[]) => {
  let i = 0;
  const calls: string[] = [];
  const fetchImpl = (async (url: string) => {
    calls.push(url);
    const body = list[Math.min(i++, list.length - 1)];
    return new Response(JSON.stringify(body), { status: 200 });
  }) as unknown as typeof fetch;
  return { fetchImpl, calls };
};

describe('awaitMessageOutcome', () => {
  test('closed 24-hour window (63016) is reported as failed', async () => {
    const { fetchImpl, calls } = statuses(
      { status: 'queued' },
      { status: 'failed', error_code: 63016 },
    );
    const r = await awaitMessageOutcome(
      creds,
      'SM1',
      fetchImpl,
      [1, 1, 1],
      noSleep,
    );
    expect(r).toEqual({ state: 'failed', errorCode: 63016 });
    expect(calls[0]).toContain('/Accounts/AC1/Messages/SM1.json');
  });

  test('undelivered counts as failed', async () => {
    const { fetchImpl } = statuses({
      status: 'undelivered',
      error_code: '63024',
    });
    const r = await awaitMessageOutcome(creds, 'SM1', fetchImpl, [1], noSleep);
    expect(r).toEqual({ state: 'failed', errorCode: 63024 });
  });

  test('sent or delivered stops early', async () => {
    const { fetchImpl, calls } = statuses({ status: 'sent' });
    const r = await awaitMessageOutcome(
      creds,
      'SM1',
      fetchImpl,
      [1, 1, 1],
      noSleep,
    );
    expect(r.state).toBe('sent');
    expect(calls.length).toBe(1);
  });

  test('still queued after all polls is pending (accepted)', async () => {
    const { fetchImpl } = statuses({ status: 'queued' });
    const r = await awaitMessageOutcome(
      creds,
      'SM1',
      fetchImpl,
      [1, 1],
      noSleep,
    );
    expect(r.state).toBe('pending');
  });

  test('network or HTTP errors while polling are not failures', async () => {
    let n = 0;
    const fetchImpl = (async () => {
      n++;
      if (n === 1) throw new Error('offline');
      return new Response('{}', { status: 500 });
    }) as unknown as typeof fetch;
    const r = await awaitMessageOutcome(
      creds,
      'SM1',
      fetchImpl,
      [1, 1],
      noSleep,
    );
    expect(r.state).toBe('pending');
  });
});

describe('purchase bill template variables', () => {
  test('fills all six placeholders', () => {
    const v = purchaseBillTemplateVariables({
      supplierName: 'Sharma Traders',
      businessName: 'Gupta General Store',
      number: 'PB-1042',
      date: '2026-12-10T00:00:00.000Z',
      total: '12450.00',
      linkPath: 'aB3dE9xY/Purchase%20Bill%20PB-1042%20-%20Sharma%20Traders.pdf',
    });
    expect(v).toEqual({
      '1': 'Sharma Traders',
      '2': 'Gupta General Store',
      '3': 'PB-1042',
      '4': '10 Dec 2026',
      '5': '12,450',
      '6': 'aB3dE9xY/Purchase%20Bill%20PB-1042%20-%20Sharma%20Traders.pdf',
    });
  });

  test('values WhatsApp would reject are cleaned', () => {
    expect(templateValue('Sharma\nTraders\t Pvt     Ltd ', 'x')).toBe(
      'Sharma Traders Pvt Ltd',
    );
    expect(templateValue('   ', 'Supplier')).toBe('Supplier');
    expect(templateValue('a'.repeat(500), 'x').length).toBe(200);
  });

  test('date is shown in India time', () => {
    // 20:00 UTC on 9 Dec is 01:30 on 10 Dec in India.
    expect(formatBillDate('2026-12-09T20:00:00.000Z')).toBe('10 Dec 2026');
    expect(formatBillDate('not a date')).toBe('not a date');
  });
});
