import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

/**
 * Guards public handoff URLs referenced by the API and Flutter client.
 * A missing route ships a SPA 404 on billingbaba.com even when the feature exists in the app.
 */
describe('public handoff routes', () => {
  const routesSource = readFileSync(join(import.meta.dirname, 'routes.tsx'), 'utf8');

  it('registers party contact import handoff', () => {
    expect(routesSource).toContain('ImportContactsPage');
    expect(routesSource).toMatch(/path="\/import-contacts\/:token"/);
  });

  it('registers collaboration invite handoff', () => {
    expect(routesSource).toContain('InvitePage');
    expect(routesSource).toMatch(/path="\/invite\/:token"/);
  });

  it('registers public invoice share handoff', () => {
    expect(routesSource).toContain('InvoicePage');
    expect(routesSource).toMatch(/path="\/invoice\/:token"/);
  });
});
