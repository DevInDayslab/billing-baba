import 'dotenv/config';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { createTestApp, login, uniqueIndianMobile } from '../helpers/app';
import { canRunDbTests } from '../helpers/env';

describe.skipIf(!canRunDbTests)('Review login integration', () => {
  let app: FastifyInstance;
  const phone = uniqueIndianMobile('7').slice(-10);
  const previous = {
    phone: process.env.REVIEW_LOGIN_PHONE,
    otp: process.env.REVIEW_LOGIN_OTP,
  };

  beforeAll(async () => {
    process.env.REVIEW_LOGIN_PHONE = phone;
    process.env.REVIEW_LOGIN_OTP = '424242';
    app = await createTestApp();
  });

  afterAll(async () => {
    process.env.REVIEW_LOGIN_PHONE = previous.phone;
    process.env.REVIEW_LOGIN_OTP = previous.otp;
    await app.close();
  });

  const reviewLogin = (otp: string) =>
    app.inject({
      method: 'POST',
      url: `${loadAppConfig().apiPrefix}/auth/review-login`,
      payload: { phone, otp },
    });

  test('first sign-in works after the demo GSTIN is taken', async () => {
    // Developer login creates a business holding the demo GSTIN.
    await login(app);

    const response = await reviewLogin('424242');

    expect(response.statusCode).toBe(200);
    const body = response.json() as { data: { businesses: unknown[] } };
    expect(body.data.businesses).toHaveLength(1);
  });

  test('a wrong code is rejected', async () => {
    expect((await reviewLogin('000000')).statusCode).toBe(401);
  });
});
