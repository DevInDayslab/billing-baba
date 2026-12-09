import { describe, expect, test } from 'bun:test';
import {
  documentFileName,
  driveFileName,
  namedFileLink,
} from '../../../src/modules/whatsapp/file-names';
import { resolveShortLink } from '../../../src/modules/whatsapp/short-links';

describe('file names', () => {
  test('documents read like "Quotation EST5 - Veer Singh.pdf"', () => {
    expect(documentFileName('estimate', 'EST5', 'VEER SINGH')).toBe(
      'Quotation EST5 - Veer Singh.pdf',
    );
    expect(documentFileName('bill_of_supply', 'INV3', 'RAHUL TRADERS')).toBe(
      'Invoice INV3 - Rahul Traders.pdf',
    );
    expect(documentFileName('delivery_challan', 'DC1', 'A/B: Co?')).toBe(
      'Delivery Challan DC1 - A B Co.pdf',
    );
  });
  test('drive files keep the title and get the right extension', () => {
    expect(
      driveFileName('Sharma Traders GST Certificate', 'application/pdf'),
    ).toBe('Sharma Traders GST Certificate.pdf');
    expect(driveFileName('Photo.jpg', 'image/jpeg')).toBe('Photo.jpg');
  });
  test('the link ends in the readable name, stays short, and expires', async () => {
    const cfg = { publicApiUrl: 'https://api.test/', apiPrefix: '/api/v1' };
    const long = `https://storage/x?sig=${'a'.repeat(1500)}`;
    const link = await namedFileLink(
      cfg,
      long,
      'Quotation EST5 - Veer Singh.pdf',
    );
    expect(link.length).toBeLessThan(200);
    expect(link.endsWith('/Quotation%20EST5%20-%20Veer%20Singh.pdf')).toBe(
      true,
    );
    const id = link.split('/drive/dl/')[1]?.split('/')[0] ?? '';
    expect(await resolveShortLink(id)).toBe(long);
    expect(await resolveShortLink(id, Date.now() + 16 * 60_000)).toBeNull();
    expect(await resolveShortLink('nope')).toBeNull();
  });
  test('without a secret the plain link is used', async () => {
    expect(
      await namedFileLink(
        { publicApiUrl: undefined, apiPrefix: '/api/v1' },
        'https://s/x',
        'a.pdf',
      ),
    ).toBe('https://s/x');
  });
});
