import { describe, expect, test } from 'bun:test';
import {
  signDownloadToken,
  verifyDownloadToken,
} from '../../../src/modules/drive/drive-upload-token';
import {
  documentFileName,
  driveFileName,
  namedFileLink,
} from '../../../src/modules/whatsapp/file-names';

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
  test('the link ends in the readable name and carries a signed, expiring token', () => {
    const cfg = {
      jwtSecret: 's3cret',
      publicApiUrl: 'https://api.test/',
      apiPrefix: '/api/v1',
    };
    const link = namedFileLink(
      cfg,
      'https://storage/x?sig=1',
      'Quotation EST5 - Veer Singh.pdf',
    );
    expect(link.endsWith('/Quotation%20EST5%20-%20Veer%20Singh.pdf')).toBe(
      true,
    );
    const token = link.split('/drive/dl/')[1]?.split('/')[0] ?? '';
    expect(verifyDownloadToken(token, 's3cret')).toBe(
      'https://storage/x?sig=1',
    );
    expect(verifyDownloadToken(token, 'other')).toBeNull();
    expect(
      verifyDownloadToken(signDownloadToken('u', 's', 10, 0), 's', 100),
    ).toBeNull();
  });
  test('without a secret the plain link is used', () => {
    expect(
      namedFileLink(
        { jwtSecret: undefined, publicApiUrl: undefined, apiPrefix: '/api/v1' },
        'https://s/x',
        'a.pdf',
      ),
    ).toBe('https://s/x');
  });
});
