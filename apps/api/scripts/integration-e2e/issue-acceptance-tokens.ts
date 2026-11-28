/**
 * Issues BB owner + NW vendor JWTs for bilateral acceptance (no live HTTP).
 * Prints shell-exportable lines to stdout.
 */
import { loadAppConfig } from '../../src/config/app_config';
import { buildApp as buildBbApp } from '../../src/app';
async function bbOwnerToken(): Promise<{ token: string; businessId: string }> {
  process.env.ENABLE_DEV_LOGIN = 'true';
  process.env.ENFORCE_ACCOUNT_LICENSE = 'false';
  process.env.NOTIFICATION_PROVIDER = 'console';
  const config = loadAppConfig();
  const app = await buildBbApp(config);
  await app.ready();
  try {
    const login = await app.inject({
      method: 'POST',
      url: `${config.apiPrefix}/auth/dev-login`,
      payload: {},
    });
    if (login.statusCode !== 200) {
      throw new Error(`dev-login failed: ${login.statusCode} ${login.body}`);
    }
    const token = (login.json() as { data: { access_token: string } }).data
      .access_token;
    const me = await app.inject({
      method: 'GET',
      url: `${config.apiPrefix}/auth/me`,
      headers: { authorization: `Bearer ${token}` },
    });
    const businessId = (
      me.json() as { data: { businesses: Array<{ id: string }> } }
    ).data.businesses[0]?.id;
    if (!businessId) {
      throw new Error('No business on dev user');
    }
    return { token, businessId };
  } finally {
    await app.close();
  }
}

const { token, businessId } = await bbOwnerToken();

console.log(`BB_E2E_OWNER_TOKEN=${token}`);
console.log(`BB_E2E_BUSINESS_ID=${businessId}`);
