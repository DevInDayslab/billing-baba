import { describe, expect, test } from 'bun:test';
import { captureIntegrationRawBody } from '../../src/modules/integrations/shared/integration-raw-body';

describe('captureIntegrationRawBody', () => {
  test('treats null/undefined as empty body (GET partner HMAC)', async () => {
    expect((await captureIntegrationRawBody(null)).toString('utf8')).toBe('');
    expect((await captureIntegrationRawBody(undefined)).toString('utf8')).toBe(
      '',
    );
  });

  test('passes through string and buffer payloads', async () => {
    expect((await captureIntegrationRawBody('{"a":1}')).toString('utf8')).toBe(
      '{"a":1}',
    );
    expect(
      (await captureIntegrationRawBody(Buffer.from('x'))).toString('utf8'),
    ).toBe('x');
  });
});
