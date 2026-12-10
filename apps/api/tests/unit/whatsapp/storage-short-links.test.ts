import { describe, expect, test } from 'bun:test';
import { dlPath } from '../../../src/modules/whatsapp/file-names';
import {
  createShortLink,
  createStorageShortLink,
  resolveShortLink,
  storageKeyOf,
} from '../../../src/modules/whatsapp/short-links';

describe('storage short links (purchase bill template button)', () => {
  test('keeps the storage key, not a signed URL, and lasts as long as asked', async () => {
    const now = 1_000_000;
    const day = 24 * 60 * 60_000;
    const token = await createStorageShortLink(
      'prod/b1/bill.pdf',
      30 * day,
      now,
    );
    const resolved = await resolveShortLink(token, now + 29 * day);
    expect(resolved).not.toBeNull();
    expect(storageKeyOf(resolved as string)).toBe('prod/b1/bill.pdf');
    expect(await resolveShortLink(token, now + 31 * day)).toBeNull();
  });

  test('ordinary links are not storage keys', async () => {
    const token = await createShortLink('https://s3.example/x?sig=1');
    expect(storageKeyOf((await resolveShortLink(token)) as string)).toBeNull();
  });

  test('dlPath matches the template button suffix {{6}}', () => {
    expect(
      dlPath('aB3dE9xY', 'Purchase Bill PB-1042 - Sharma Traders.pdf'),
    ).toBe('aB3dE9xY/Purchase%20Bill%20PB-1042%20-%20Sharma%20Traders.pdf');
  });
});
