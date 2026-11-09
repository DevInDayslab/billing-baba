import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { ROUTES, headTags, jsonLdFor, routeFor } from './seo';

const publicDir = join(import.meta.dirname, '..', '..', 'public');
const indexable = ROUTES.filter((r) => !r.noindex);

describe('SEO route table', () => {
  it('has unique paths, titles and descriptions for indexable pages', () => {
    expect(new Set(ROUTES.map((r) => r.path)).size).toBe(ROUTES.length);
    expect(new Set(indexable.map((r) => r.title)).size).toBe(indexable.length);
    expect(new Set(indexable.map((r) => r.description)).size).toBe(indexable.length);
  });

  it('keeps titles and descriptions within search-result limits', () => {
    for (const r of indexable) {
      expect(r.title.length, r.path).toBeLessThanOrEqual(66);
      expect(r.description.length, r.path).toBeGreaterThanOrEqual(60);
      expect(r.description.length, r.path).toBeLessThanOrEqual(165);
    }
  });

  it('has an Open Graph image on disk for every route', () => {
    for (const r of ROUTES) {
      expect(existsSync(join(publicDir, 'og', `${r.og.key}.png`)), r.og.key).toBe(true);
    }
    expect(existsSync(join(publicDir, 'og', 'default.png'))).toBe(true);
  });

  it('emits canonical, Open Graph and Twitter tags', () => {
    const tags = headTags(routeFor('/pricing'));
    const meta = (k: string) =>
      tags.find((t) => t.tag === 'meta' && (t.attrs.property === k || t.attrs.name === k));
    expect(tags.some((t) => t.tag === 'link' && t.attrs.href === 'https://billingbaba.com/pricing')).toBe(true);
    for (const k of ['og:title', 'og:description', 'og:image', 'og:url', 'twitter:card', 'twitter:image']) {
      expect(meta(k), k).toBeTruthy();
    }
  });

  it('marks utility, token and unknown routes noindex', () => {
    expect(routeFor('/invite/abc').noindex).toBe(true);
    expect(routeFor('/invoice/abc').noindex).toBe(true);
    expect(routeFor('/reset-password').noindex).toBe(true);
    expect(routeFor('/does-not-exist').noindex).toBe(true);
    expect(routeFor('/pricing').noindex).toBeFalsy();
  });

  it('produces valid JSON-LD with breadcrumbs and FAQ where relevant', () => {
    const home = JSON.stringify(jsonLdFor(routeFor('/')));
    expect(home).toContain('SoftwareApplication');
    expect(home).toContain('FAQPage');
    expect(home).toContain('Organization');
    expect(JSON.stringify(jsonLdFor(routeFor('/features/pos')))).toContain('BreadcrumbList');
  });
});
