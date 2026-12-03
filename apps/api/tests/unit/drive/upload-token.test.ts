import { describe, expect, test } from 'bun:test';
import {
  signUploadToken,
  verifyUploadToken,
} from '../../../src/modules/drive/drive-upload-token';

const claims = {
  accountId: 'a1',
  businessId: 'b1',
  phoneE164: '+919811111111',
};

describe('upload token', () => {
  test('round-trips and expires', () => {
    const t = signUploadToken(claims, 'secret', 1000, 5000);
    expect(verifyUploadToken(t, 'secret', 5500)).toEqual(claims);
    expect(verifyUploadToken(t, 'secret', 6001)).toBeNull();
  });
  test('rejects tampering and a different secret', () => {
    const t = signUploadToken(claims, 'secret');
    const [body, sig] = t.split('.');
    const forged = Buffer.from(
      JSON.stringify({ ...claims, accountId: 'other', exp: Date.now() + 9e6 }),
    ).toString('base64url');
    expect(verifyUploadToken(`${forged}.${sig}`, 'secret')).toBeNull();
    expect(verifyUploadToken(t, 'other-secret')).toBeNull();
    expect(verifyUploadToken(`${body}.x`, 'secret')).toBeNull();
    expect(verifyUploadToken('garbage', 'secret')).toBeNull();
  });
});
