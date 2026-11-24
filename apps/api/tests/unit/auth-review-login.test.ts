import { describe, expect, test } from 'bun:test';
import { loadAppConfig } from '../../src/config/app_config';

describe('review login / dev login configuration', () => {
  test('dev login is never enabled in production', () => {
    const saved = { ...process.env };
    try {
      process.env.NODE_ENV = 'production';
      process.env.ENABLE_DEV_LOGIN = 'true';
      process.env.JWT_SECRET = process.env.JWT_SECRET ?? 'x'.repeat(40);
      const config = loadAppConfig();
      expect(config.enableDevLogin).toBe(false);
    } finally {
      process.env = saved;
    }
  });

  test('review login stays disabled unless both phone and otp are set', () => {
    const saved = { ...process.env };
    try {
      process.env.NODE_ENV = 'test';
      delete process.env.REVIEW_LOGIN_PHONE;
      delete process.env.REVIEW_LOGIN_OTP;
      const config = loadAppConfig();
      expect(config.reviewLoginPhone).toBeUndefined();
      expect(config.reviewLoginOtp).toBeUndefined();
    } finally {
      process.env = saved;
    }
  });
});
